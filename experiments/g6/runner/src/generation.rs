use std::num::NonZeroU32;
use std::time::{Duration, Instant};

use llama_cpp_2::context::LlamaContext;
use llama_cpp_2::context::params::LlamaContextParams;
use llama_cpp_2::llama_batch::LlamaBatch;
use llama_cpp_2::sampling::LlamaSampler;
use llama_cpp_2::token::LlamaToken;
use llama_cpp_2::token_type::LlamaTokenAttr;
use pulsys_slm::{Control, SlmError};
use serde::Serialize;

use crate::model::Model;
use crate::sampling::Sampling;

pub const TURN_TIMEOUT: Duration = Duration::from_secs(90);
pub const EXTRACT_TOKENS: u32 = 384;
const CONTEXT_TOKENS: u32 = 4096;
const BATCH_TOKENS: u32 = 512;
const THREADS: i32 = 4;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Default)]
#[serde(rename_all = "lowercase")]
pub enum Finish {
    Eog,
    Limit,
    #[default]
    Error,
    Timeout,
}

#[derive(Debug, Default, Serialize)]
pub struct Generation {
    pub output: String,
    pub finish: Finish,
    pub input_tokens: usize,
    pub output_tokens: u32,
    pub ttft_ms: Option<f64>,
    pub elapsed_ms: f64,
    pub last_token_ms: Option<f64>,
    pub error: Option<String>,
}

impl Generation {
    pub fn rejected(start: Instant, error: impl Into<String>) -> Self {
        Self {
            elapsed_ms: elapsed_ms(start),
            error: Some(error.into()),
            ..Self::default()
        }
    }

    pub fn can_validate(&self) -> bool {
        self.error.is_none() && matches!(self.finish, Finish::Eog | Finish::Limit)
    }

    fn with_outcome(
        mut self,
        result: Result<Finish, GenerationError>,
        output: OutputBuffer,
        started: Instant,
    ) -> Self {
        let (finish, error) = match result {
            Ok(finish) if output.has_pending_bytes() => (finish, Some("incomplete_output_utf8")),
            Ok(finish) => (finish, None),
            Err(GenerationError::Failed(reason)) => (Finish::Error, Some(reason)),
            Err(GenerationError::Timeout) => (Finish::Timeout, Some("timeout")),
        };
        self.output = output.visible;
        self.finish = finish;
        self.error = error.map(str::to_owned);
        self.elapsed_ms = elapsed_ms(started);
        self
    }
}

pub enum OnTokenLimit {
    CheckEog,
    Stop,
}

pub struct GenerationRequest<'a> {
    pub prompt: &'a str,
    pub grammar: &'a str,
    pub max_tokens: u32,
    pub on_limit: OnTokenLimit,
    pub sampling: Sampling,
}

#[derive(Debug)]
enum GenerationError {
    Failed(&'static str),
    Timeout,
}

impl From<SlmError> for GenerationError {
    fn from(err: SlmError) -> Self {
        match err {
            SlmError::Timeout => Self::Timeout,
            SlmError::Cancelled => Self::Failed("cancelled"),
            _ => Self::Failed("control_failed"),
        }
    }
}

pub fn elapsed_ms(start: Instant) -> f64 {
    start.elapsed().as_secs_f64() * 1_000.0
}

pub fn context_params() -> LlamaContextParams {
    LlamaContextParams::default()
        .with_n_ctx(NonZeroU32::new(CONTEXT_TOKENS))
        .with_n_batch(BATCH_TOKENS)
        .with_n_ubatch(BATCH_TOKENS)
        .with_n_threads(THREADS)
        .with_n_threads_batch(THREADS)
        .with_offload_kqv(false)
        .with_op_offload(false)
}

pub fn generate(
    model: &Model,
    request: &GenerationRequest<'_>,
    started: Instant,
    control: &Control<'_>,
) -> Generation {
    let mut output = OutputBuffer::default();
    let mut generation = Generation::default();
    let result = decode(
        model,
        request,
        started,
        control,
        &mut generation,
        &mut output,
    );
    generation.with_outcome(result, output, started)
}

fn decode(
    model: &Model,
    request: &GenerationRequest<'_>,
    started: Instant,
    control: &Control<'_>,
    generation: &mut Generation,
    output: &mut OutputBuffer,
) -> Result<Finish, GenerationError> {
    control.check()?;
    let vocab = model.llama.vocab();
    let tokens = vocab.tokenize(request.prompt.as_bytes(), vocab.should_add_bos(), true);
    generation.input_tokens = tokens.len();
    control.check()?;
    let mut position = validated_prompt_len(tokens.len(), request.max_tokens)?;
    let mut grammar = LlamaSampler::grammar(&model.llama, request.grammar, "root")
        .map_err(|_| GenerationError::Failed("invalid_grammar"))?;
    let mut greedy = LlamaSampler::greedy();
    let mut context = model
        .llama
        .new_context(&model.backend, context_params())
        .map_err(|_| GenerationError::Failed("context_creation_failed"))?;
    let batch_cap = usize::try_from(context.n_batch().min(BATCH_TOKENS))
        .ok()
        .filter(|cap| *cap > 0)
        .ok_or(GenerationError::Failed("invalid_batch_size"))?;
    let mut batch = LlamaBatch::new(batch_cap, 1);
    let mut logits = evaluate_prompt(&mut context, &mut batch, &tokens, batch_cap, control)?;
    loop {
        control.check()?;
        let token = request
            .sampling
            .sample(&context, logits, &mut grammar, &mut greedy)
            .ok_or(GenerationError::Failed("no_valid_output_token"))?;
        control.check()?;
        if vocab.is_eog(token) {
            return Ok(Finish::Eog);
        }
        // Sampling after the final budgeted token detects EOG without adding an output token.
        if generation.output_tokens == request.max_tokens {
            return Ok(Finish::Limit);
        }
        generation.output_tokens += 1;
        let attrs = vocab.attr(token);
        if attrs.intersects(LlamaTokenAttr::Control | LlamaTokenAttr::Unknown) {
            return Err(GenerationError::Failed("unexpected_output_token"));
        }
        let piece = vocab.token_to_piece(token, false, None);
        let length_before = output.visible.len();
        let appended = output.append(&piece);
        if output.visible.len() > length_before {
            let at_ms = elapsed_ms(started);
            generation.ttft_ms.get_or_insert(at_ms);
            generation.last_token_ms = Some(at_ms);
        }
        appended?;
        if generation.output_tokens == request.max_tokens
            && matches!(request.on_limit, OnTokenLimit::Stop)
        {
            control.check()?;
            return Ok(Finish::Limit);
        }
        grammar.accept(token);
        batch.clear();
        add_token(&mut batch, token, position, true)?;
        position += 1;
        decode_batch(&mut context, &mut batch, control)?;
        logits = 0;
    }
}

fn validated_prompt_len(input_tokens: usize, max_tokens: u32) -> Result<usize, GenerationError> {
    let n = u32::try_from(input_tokens).map_err(|_| GenerationError::Failed("context_exceeded"))?;
    if n == 0 {
        return Err(GenerationError::Failed("empty_prompt_tokens"));
    }
    if max_tokens == 0
        || n.checked_add(max_tokens)
            .is_none_or(|total| total > CONTEXT_TOKENS)
    {
        return Err(GenerationError::Failed("context_exceeded"));
    }
    Ok(input_tokens)
}

fn evaluate_prompt(
    context: &mut LlamaContext<'_>,
    batch: &mut LlamaBatch<'_>,
    tokens: &[LlamaToken],
    batch_cap: usize,
    control: &Control<'_>,
) -> Result<i32, GenerationError> {
    let mut offset = 0;
    let mut logits = 0;
    for chunk in tokens.chunks(batch_cap) {
        control.check()?;
        batch.clear();
        for token in chunk {
            add_token(batch, *token, offset, offset + 1 == tokens.len())?;
            offset += 1;
        }
        decode_batch(context, batch, control)?;
        // The only requested logits belong to the last token of the final prompt batch.
        logits = i32::try_from(chunk.len() - 1)
            .map_err(|_| GenerationError::Failed("invalid_batch_index"))?;
    }
    Ok(logits)
}

fn add_token(
    batch: &mut LlamaBatch<'_>,
    token: LlamaToken,
    position: usize,
    logits: bool,
) -> Result<(), GenerationError> {
    let position =
        i32::try_from(position).map_err(|_| GenerationError::Failed("context_exceeded"))?;
    batch
        .add(token, position, &[0], logits)
        .map_err(|_| GenerationError::Failed("batch_add_failed"))
}

fn decode_batch(
    context: &mut LlamaContext<'_>,
    batch: &mut LlamaBatch<'_>,
    control: &Control<'_>,
) -> Result<(), GenerationError> {
    control.check()?;
    let decoded = context.decode(batch);
    control.check()?;
    decoded.map_err(|_| GenerationError::Failed("decode_failed"))
}

#[derive(Default)]
struct OutputBuffer {
    visible: String,
    pending: Vec<u8>,
}

impl OutputBuffer {
    fn has_pending_bytes(&self) -> bool {
        !self.pending.is_empty()
    }

    fn append(&mut self, piece: &[u8]) -> Result<(), GenerationError> {
        self.pending.extend_from_slice(piece);
        let error = match std::str::from_utf8(&self.pending) {
            Ok(text) => {
                self.visible.push_str(text);
                self.pending.clear();
                return Ok(());
            }
            Err(error) => error,
        };
        let tail = self.pending.split_off(error.valid_up_to());
        let prefix = std::str::from_utf8(&self.pending)
            .map_err(|_| GenerationError::Failed("invalid_output_utf8"))?;
        self.visible.push_str(prefix);
        self.pending = tail;
        if error.error_len().is_some() {
            return Err(GenerationError::Failed("invalid_output_utf8"));
        }
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use std::time::Instant;

    use super::{
        CONTEXT_TOKENS, EXTRACT_TOKENS, Finish, Generation, OutputBuffer, validated_prompt_len,
    };

    #[test]
    fn complete_utf8_can_span_tokens() {
        let mut output = OutputBuffer::default();
        assert!(output.append(b"A\xc3").is_ok());
        assert_eq!(output.visible, "A");
        assert!(output.has_pending_bytes());
        assert!(output.append(b"\xb1").is_ok());
        assert_eq!(output.visible, "Añ");
        assert!(!output.has_pending_bytes());
    }

    #[test]
    fn malformed_utf8_fails_and_retains_its_valid_prefix() {
        let mut output = OutputBuffer::default();
        assert!(output.append(b"A\xc3").is_ok());
        assert!(output.append(b"X").is_err());
        assert_eq!(output.visible, "A");
    }

    #[test]
    fn a_complete_prefix_with_trailing_partial_utf8_cannot_be_validated_at_the_limit() {
        let mut complete = OutputBuffer::default();
        assert!(complete.append(b"{}").is_ok());
        let mut partial = OutputBuffer::default();
        assert!(partial.append(b"{}\xc3").is_ok());

        let time = Instant::now();
        let complete = Generation::default().with_outcome(Ok(Finish::Limit), complete, time);
        let partial = Generation::default().with_outcome(Ok(Finish::Limit), partial, time);
        assert_eq!(complete.output, partial.output);
        assert_eq!(partial.finish, Finish::Limit);
        assert!(complete.can_validate());
        assert!(!partial.can_validate());
        assert_eq!(partial.error.as_deref(), Some("incomplete_output_utf8"));
    }

    #[test]
    fn full_output_budget_is_reserved_in_context() -> Result<(), std::num::TryFromIntError> {
        let accepted = usize::try_from(CONTEXT_TOKENS - EXTRACT_TOKENS)?;
        assert!(validated_prompt_len(accepted, EXTRACT_TOKENS).is_ok());
        assert!(validated_prompt_len(accepted + 1, EXTRACT_TOKENS).is_err());
        assert!(validated_prompt_len(0, EXTRACT_TOKENS).is_err());
        Ok(())
    }
}
