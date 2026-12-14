#![forbid(unsafe_code)]

mod generation;
mod model;
mod protocol;
mod sampling;
mod vitals;

use std::error::Error;
use std::ffi::OsString;
use std::io;
use std::path::PathBuf;
use std::process::ExitCode;
use std::time::Instant;

use pulsys_core::interpret::{MAX_INPUT_CHARS, interpret};
use pulsys_core::proposal::{Proposal, ProposalIssue};
use pulsys_slm::{
    CancelToken, Control, Deadline, PROPOSAL_GBNF, service::granite_interpreter_manifest,
};
use serde::Serialize;

use generation::{
    EXTRACT_TOKENS, Generation, GenerationRequest, OnTokenLimit, TURN_TIMEOUT, generate,
};
use model::{Model, ModelSpec, valid_sha256};
use protocol::{ExtractRequest, Rejection, TextRequest, inputs, write_json};
use sampling::Sampling;
use vitals::vitals;

const CONTRACT: &str = include_str!("../contract.gbnf");
const USAGE: &str = "usage: g6-runner rules | (extract|vitals) <path.gguf> <bytes> <sha256>";

enum Command {
    Rules,
    Extract(ModelSpec),
    Vitals(ModelSpec),
}

#[derive(Serialize)]
struct RulesResponse {
    id: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    proposal: Option<Proposal>,
    #[serde(skip_serializing_if = "Option::is_none")]
    issues: Option<Vec<ProposalIssue>>,
    elapsed_us: u128,
    #[serde(skip_serializing_if = "Option::is_none")]
    error: Option<&'static str>,
}

#[derive(Serialize)]
struct ExtractResponse {
    id: Option<String>,
    #[serde(flatten)]
    generation: Generation,
}

fn main() -> ExitCode {
    match run(std::env::args_os().skip(1)) {
        Ok(()) => ExitCode::SUCCESS,
        Err(error) => {
            eprintln!("g6-runner: {error}");
            ExitCode::FAILURE
        }
    }
}

fn run(args: impl Iterator<Item = OsString>) -> Result<(), Box<dyn Error>> {
    let input = io::stdin().lock();
    let mut output = io::stdout().lock();
    match parse_command(args)? {
        Command::Rules => inputs(input, &mut output, rules)?,
        Command::Extract(spec) => {
            let grammar = CONTRACT.replace("\r\n", "\n");
            let (model, ready) = Model::load(&spec, &grammar, None)?;
            write_json(&mut output, &ready)?;
            inputs(input, &mut output, |request, start| {
                extract(request, &model, &grammar, start)
            })?;
        }
        Command::Vitals(spec) => {
            let manifest = granite_interpreter_manifest();
            let (model, ready) = Model::load(&spec, PROPOSAL_GBNF, Some("granite"))?;
            write_json(&mut output, &ready)?;
            inputs(input, &mut output, |request, start| {
                vitals(request, &model, &manifest.version, start)
            })?;
        }
    }
    Ok(())
}

fn parse_command(mut args: impl Iterator<Item = OsString>) -> Result<Command, Box<dyn Error>> {
    let command = args.next().ok_or(USAGE)?;
    match command.to_str() {
        Some("rules") if args.next().is_none() => Ok(Command::Rules),
        Some("extract" | "vitals") => {
            let path = PathBuf::from(args.next().ok_or(USAGE)?);
            let bytes = args.next().ok_or(USAGE)?;
            let bytes = bytes
                .to_str()
                .and_then(|arg| arg.parse().ok())
                .filter(|bytes| *bytes > 0)
                .ok_or("invalid_model_size")?;
            let sha256 = args
                .next()
                .ok_or(USAGE)?
                .into_string()
                .map_err(|_| "invalid_model_hash")?;
            if !valid_sha256(&sha256) {
                return Err("invalid_model_hash".into());
            }
            if args.next().is_some() {
                return Err(USAGE.into());
            }
            let spec = ModelSpec {
                path,
                bytes,
                sha256,
            };
            Ok(if command == "extract" {
                Command::Extract(spec)
            } else {
                Command::Vitals(spec)
            })
        }
        _ => Err(USAGE.into()),
    }
}

fn rules(request: Result<TextRequest, Rejection>, start: Instant) -> RulesResponse {
    let (id, result) = match request {
        Ok(request) if request.text.chars().count() <= MAX_INPUT_CHARS => {
            let proposal = interpret(&request.text);
            let issues = proposal.check(&request.text);
            (Some(request.id), Ok((proposal, issues)))
        }
        Ok(request) => (Some(request.id), Err("text_too_long")),
        Err(rejection) => (rejection.id, Err(rejection.code)),
    };
    match result {
        Ok((proposal, issues)) => RulesResponse {
            id,
            proposal: Some(proposal),
            issues: Some(issues),
            elapsed_us: start.elapsed().as_micros(),
            error: None,
        },
        Err(error) => RulesResponse {
            id,
            proposal: None,
            issues: None,
            elapsed_us: start.elapsed().as_micros(),
            error: Some(error),
        },
    }
}

fn extract(
    request: Result<ExtractRequest, Rejection>,
    model: &Model,
    grammar: &str,
    start: Instant,
) -> ExtractResponse {
    match request {
        Ok(request) => {
            let generation = generate(
                model,
                &GenerationRequest {
                    prompt: &request.prompt,
                    grammar,
                    max_tokens: EXTRACT_TOKENS,
                    on_limit: OnTokenLimit::CheckEog,
                    sampling: Sampling::ExactPrefix,
                },
                start,
                &turn_control(start),
            );
            ExtractResponse {
                id: Some(request.id),
                generation,
            }
        }
        Err(rejection) => ExtractResponse {
            id: rejection.id,
            generation: Generation::rejected(start, rejection.code),
        },
    }
}

fn turn_control(start: Instant) -> Control<'static> {
    Control::without_progress(
        CancelToken::new(),
        Deadline::from_start(start, TURN_TIMEOUT),
    )
}
