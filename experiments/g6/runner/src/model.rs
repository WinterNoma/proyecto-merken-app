use std::error::Error;
use std::fs::{File, OpenOptions};
use std::io::{BufReader, Read};
use std::path::{Path, PathBuf};
use std::time::Instant;

use llama_cpp_2::gguf::GgufContext;
use llama_cpp_2::llama_backend::LlamaBackend;
use llama_cpp_2::model::LlamaModel;
use llama_cpp_2::model::params::LlamaModelParams;
use llama_cpp_2::sampling::LlamaSampler;
use llama_cpp_2::{LogOptions, send_logs_to_tracing};
use serde::Serialize;
use sha2::{Digest, Sha256};

use crate::generation::{context_params, elapsed_ms};

pub struct ModelSpec {
    pub path: PathBuf,
    pub bytes: u64,
    pub sha256: String,
}

pub struct Model {
    pub llama: LlamaModel,
    pub backend: LlamaBackend,
    _file: File,
}

#[derive(Serialize)]
pub struct Ready {
    ready: bool,
    load_ms: f64,
    verify_ms: f64,
}

impl Model {
    pub fn load(
        spec: &ModelSpec,
        grammar: &str,
        architecture: Option<&str>,
    ) -> Result<(Self, Ready), Box<dyn Error>> {
        let verify_start = Instant::now();
        let file = open_for_verification(&spec.path)?;
        let size = file.metadata()?;
        if !size.is_file() || size.len() != spec.bytes {
            return Err("model_size_mismatch".into());
        }
        verify_bytes(BufReader::new(&file), spec.bytes, &spec.sha256)?;
        let verify_ms = elapsed_ms(verify_start);

        let load_start = Instant::now();
        send_logs_to_tracing(LogOptions::default().with_logs_enabled(false));
        let mut backend = LlamaBackend::init()?;
        backend.void_logs();
        let metadata = GgufContext::from_file(&spec.path).ok_or("model_metadata_invalid")?;
        if metadata.find_key("split.count") >= 0 {
            return Err("model_split_unsupported".into());
        }
        drop(metadata);
        let params = LlamaModelParams::default().with_n_gpu_layers(0);
        let llama = LlamaModel::load_from_file(&backend, &spec.path, &params)
            .map_err(|_| "model_load_failed")?;
        if let Some(architecture) = architecture
            && llama.meta_val_str("general.architecture").ok().as_deref() != Some(architecture)
        {
            return Err("model_architecture_mismatch".into());
        }
        LlamaSampler::grammar(&llama, grammar, "root").map_err(|_| "invalid_grammar")?;
        llama
            .new_context(&backend, context_params())
            .map_err(|_| "context_creation_failed")?;
        let ready = Ready {
            ready: true,
            load_ms: elapsed_ms(load_start),
            verify_ms,
        };
        Ok((
            Self {
                llama,
                backend,
                _file: file,
            },
            ready,
        ))
    }
}

pub fn valid_sha256(input: &str) -> bool {
    input.len() == 64 && input.bytes().all(|byte| byte.is_ascii_hexdigit())
}

fn open_for_verification(path: &Path) -> std::io::Result<File> {
    let mut options = OpenOptions::new();
    options.read(true);
    #[cfg(windows)]
    {
        use std::os::windows::fs::OpenOptionsExt;
        // Keep other read handles compatible with llama.cpp, and block writes and replacement.
        options.share_mode(1);
    }
    options.open(path)
}

fn verify_bytes(
    mut input: impl Read,
    expected_size: u64,
    expected_sha256: &str,
) -> Result<(), Box<dyn Error>> {
    let mut buffer = [0; 64 * 1024];
    let mut digest = Sha256::new();
    let mut bytes = 0_u64;
    loop {
        let read = input.read(&mut buffer)?;
        if read == 0 {
            break;
        }
        bytes = bytes
            .checked_add(u64::try_from(read)?)
            .ok_or("model_size_mismatch")?;
        if bytes > expected_size {
            return Err("model_size_mismatch".into());
        }
        digest.update(buffer.get(..read).ok_or("model_read_invalid")?);
    }
    if bytes != expected_size {
        return Err("model_size_mismatch".into());
    }
    if !format!("{:x}", digest.finalize()).eq_ignore_ascii_case(expected_sha256) {
        return Err("model_hash_mismatch".into());
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::verify_bytes;

    const HASH: &str = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad";

    #[test]
    fn verification_checks_size_and_digest_against_expected_values() {
        assert!(verify_bytes(b"abc".as_slice(), 3, &HASH.to_ascii_uppercase()).is_ok());
        assert_eq!(
            verify_bytes(b"abc".as_slice(), 4, HASH)
                .err()
                .map(|e| e.to_string())
                .as_deref(),
            Some("model_size_mismatch")
        );
        assert_eq!(
            verify_bytes(b"abcd".as_slice(), 3, HASH)
                .err()
                .map(|e| e.to_string())
                .as_deref(),
            Some("model_size_mismatch")
        );
        assert_eq!(
            verify_bytes(b"abC".as_slice(), 3, HASH)
                .err()
                .map(|e| e.to_string())
                .as_deref(),
            Some("model_hash_mismatch")
        );
    }
}
