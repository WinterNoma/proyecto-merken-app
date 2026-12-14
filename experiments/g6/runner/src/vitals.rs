use std::time::Instant;

use pulsys_core::interpret::MAX_INPUT_CHARS;
use pulsys_core::proposal::{Proposal, ProposalIssue};
use pulsys_slm::{
    Control, Engine, EngineErrorCode, GenerateRequest, Interpreter, SlmError, SlmInterpreter,
    llama::ChatTemplate,
};
use serde::Serialize;

use crate::generation::{
    Finish, Generation, GenerationRequest, OnTokenLimit, elapsed_ms, generate,
};
use crate::model::Model;
use crate::protocol::{Rejection, TextRequest};
use crate::sampling::Sampling;
use crate::turn_control;

#[derive(Serialize)]
pub struct VitalsResponse {
    id: Option<String>,
    #[serde(flatten)]
    generation: Generation,
    proposal: Option<Proposal>,
    issues: Option<Vec<ProposalIssue>>,
    raw_issues: Option<Vec<ProposalIssue>>,
}

struct MeasuredEngine<'a> {
    model: &'a Model,
    start: Instant,
    report: Option<Generation>,
}

impl Engine for MeasuredEngine<'_> {
    fn generate(
        &mut self,
        request: &GenerateRequest,
        control: &mut Control<'_>,
    ) -> Result<String, SlmError> {
        let grammar = request
            .grammar
            .as_deref()
            .ok_or(SlmError::Engine(EngineErrorCode::InvalidGrammar))?;
        let prompt = ChatTemplate::Granite.format(&request.system, &request.prompt);
        let measured = generate(
            self.model,
            &GenerationRequest {
                prompt: &prompt,
                grammar,
                max_tokens: request.max_tokens,
                on_limit: OnTokenLimit::Stop,
                sampling: Sampling::FullVocabulary,
            },
            self.start,
            control,
        );
        let result = match measured.finish {
            _ if measured.can_validate() => Ok(measured.output.clone()),
            Finish::Timeout => Err(SlmError::Timeout),
            _ => Err(SlmError::Engine(EngineErrorCode::GenerationFailed)),
        };
        self.report = Some(measured);
        result
    }
}

pub fn vitals(
    request: Result<TextRequest, Rejection>,
    model: &Model,
    model_version: &str,
    start: Instant,
) -> VitalsResponse {
    let (id, result) = match request {
        Err(rejected) => (rejected.id, Err(rejected.code)),
        Ok(request) => {
            let status = if request.text.chars().count() > MAX_INPUT_CHARS {
                Err("text_too_long")
            } else {
                Ok(request.text)
            };
            (Some(request.id), status)
        }
    };
    let text = match result {
        Ok(text) => text,
        Err(error) => {
            return VitalsResponse {
                id,
                generation: Generation::rejected(start, error),
                proposal: None,
                issues: None,
                raw_issues: None,
            };
        }
    };
    let engine = MeasuredEngine {
        model,
        start,
        report: None,
    };
    let mut interpreter = SlmInterpreter::new(engine, model_version);
    let interpreted = interpreter.interpret(&text, &mut turn_control(start));
    let generation = interpreter.into_engine().report.unwrap_or_default();
    measured_response(id, &text, generation, interpreted, start)
}

fn measured_response(
    id: Option<String>,
    text: &str,
    mut generation: Generation,
    interpreted: Result<Proposal, SlmError>,
    start: Instant,
) -> VitalsResponse {
    let raw_issues = if generation.can_validate() {
        serde_json::from_str::<Proposal>(&generation.output)
            .ok()
            .map(|proposal| proposal.check(text))
    } else {
        None
    };
    let proposal = match interpreted {
        Ok(proposal) => Some(proposal),
        Err(error) => {
            generation
                .error
                .get_or_insert_with(|| describe_error(&error));
            if error == SlmError::Timeout && generation.finish == Finish::Error {
                generation.finish = Finish::Timeout;
            }
            None
        }
    };
    let issues = proposal.as_ref().map(|proposal| proposal.check(text));
    generation.elapsed_ms = elapsed_ms(start);
    VitalsResponse {
        id,
        generation,
        proposal,
        issues,
        raw_issues,
    }
}

fn describe_error(error: &SlmError) -> String {
    match error {
        SlmError::InvalidOutput(issues) => issues
            .first()
            .map_or_else(|| "invalid_output".to_owned(), |issue| issue.code.clone()),
        SlmError::Timeout => "timeout".to_owned(),
        _ => error.to_string(),
    }
}

#[cfg(test)]
mod tests {
    use std::time::Instant;

    use pulsys_core::interpret::interpret;
    use pulsys_slm::{OutputIssue, SlmError};

    use super::{Finish, Generation, measured_response};

    #[test]
    fn reports_raw_and_processed_validation_separately() -> serde_json::Result<()> {
        let text = "Hola";
        let proposal = interpret(text);
        let raw = serde_json::to_string(&proposal)?;
        let generation = Generation {
            finish: Finish::Limit,
            output: raw,
            ..Generation::default()
        };
        let error = SlmError::InvalidOutput(vec![OutputIssue::new("test_failure", "test")]);
        let response = measured_response(
            Some("one".to_owned()),
            text,
            generation,
            Err(error),
            Instant::now(),
        );
        assert_eq!(response.generation.finish, Finish::Limit);
        assert_eq!(response.generation.error.as_deref(), Some("test_failure"));
        assert_eq!(response.raw_issues, Some(proposal.check(text)));
        assert!(response.proposal.is_none());
        assert!(response.issues.is_none());
        Ok(())
    }
}
