mod persist;
mod validation;

#[cfg(test)]
mod tests;

use crate::{
    Store, StoreError, new_id_at,
    pulse::{
        Confirmation, DemoTarget, PulseOutboxState, PulseTarget, PulseWarning, checked_timestamp,
        needs_approval, normalized_key,
        receipt::{hash_fields, replay_receipt, store_receipt},
        target::{action_context, revalidate_context},
    },
    reading::RecordValue,
    records::err,
};
use pulsys_core::{
    catalog::BodyZone,
    record::{EventKind, RecordSource},
    time::Timestamp,
};
use rusqlite::TransactionBehavior;
use serde::{Deserialize, Serialize};

use persist::write_action;
use validation::ValidatedAction;

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub enum ActionContent {
    Record {
        value: RecordValue,
        note: Option<String>,
        replaces: Option<String>,
    },
    Event {
        kind: EventKind,
        message: Option<String>,
        body_zone: Option<BodyZone>,
    },
}

impl ActionContent {
    fn is_event(&self) -> bool {
        matches!(self, Self::Event { .. })
    }
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct ManualDraft {
    pub key: String,
    pub at_ms: i64,
    pub content: ActionContent,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct PreparedAction {
    pub key: String,
    pub at_ms: i64,
    pub content: ActionContent,
    pub target: PulseTarget,
    pub correction_root_id: Option<String>,
    pub demo_to_replace: Option<DemoTarget>,
    pub warnings: Vec<PulseWarning>,
    pub confirmation: Confirmation,
    review_fingerprint: [u8; 32],
}

impl PreparedAction {
    pub fn approve(mut self) -> Self {
        self.confirmation = Confirmation::Approved;
        self
    }

    pub fn requires_confirmation(&self) -> bool {
        self.confirmation.is_pending(
            self.content.is_event()
                || needs_approval(self.demo_to_replace.as_ref(), &self.warnings),
        )
    }

    fn fingerprint(&self) -> Result<[u8; 32], StoreError> {
        hash_fields(&(
            "save_manual.v1",
            &self.target,
            &self.correction_root_id,
            &self.content,
            self.at_ms,
        ))
    }

    fn review_hash(&self) -> Result<[u8; 32], StoreError> {
        hash_fields(&(
            "review_manual.v1",
            &self.key,
            self.at_ms,
            &self.content,
            &self.target,
            &self.correction_root_id,
            &self.demo_to_replace,
            &self.warnings,
        ))
    }

    fn with_review_fingerprint(mut self) -> Result<Self, StoreError> {
        self.review_fingerprint = self.review_hash()?;
        Ok(self)
    }

    fn validate_review(&self) -> Result<(), StoreError> {
        if self.review_fingerprint == self.review_hash()? {
            return Ok(());
        }
        ValidatedAction::new(&self.content, self.at_ms)?;
        Err(err(
            "action_expired",
            "key",
            "The prepared action has changed",
        ))
    }
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct ManualReceipt {
    pub key: String,
    pub entity_id: String,
    pub root_id: Option<String>,
    pub source: Option<RecordSource>,
    pub content: ActionContent,
    pub at_ms: i64,
    pub logged_at_ms: i64,
    pub is_demo: bool,
    pub outbox_state: PulseOutboxState,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub enum ManualOutcome {
    NeedsConfirmation(PreparedAction),
    Saved(ManualReceipt),
}

impl Store {
    pub fn prepare_action(
        &self,
        draft: ManualDraft,
        now: Timestamp,
    ) -> Result<PreparedAction, StoreError> {
        let key = normalized_key(&draft.key)?;
        let validated = ValidatedAction::new(&draft.content, draft.at_ms)?;
        let tx = self.conn.unchecked_transaction()?;
        let context = action_context(&tx, validated.correction())?;
        let warnings = validated.warnings(now);
        let required =
            draft.content.is_event() || needs_approval(context.demo_to_replace.as_ref(), &warnings);
        PreparedAction {
            key,
            at_ms: draft.at_ms,
            content: draft.content,
            target: context.target,
            correction_root_id: context.correction_root_id,
            demo_to_replace: context.demo_to_replace,
            warnings,
            confirmation: Confirmation::from_requirement(required),
            review_fingerprint: [0; 32],
        }
        .with_review_fingerprint()
    }

    pub fn confirm_action(
        &mut self,
        mut action: PreparedAction,
        clock: impl FnOnce() -> Result<Timestamp, StoreError>,
        app_version: &str,
    ) -> Result<ManualOutcome, StoreError> {
        action.key = normalized_key(&action.key)?;
        action.validate_review()?;
        let fingerprint = action.fingerprint()?;
        let tx = self
            .conn
            .transaction_with_behavior(TransactionBehavior::Immediate)?;
        if let Some(receipt) = replay_receipt(&tx, &action.key, &fingerprint)? {
            return Ok(ManualOutcome::Saved(receipt));
        }

        let validated = ValidatedAction::new(&action.content, action.at_ms)?;
        let context = revalidate_context(
            &tx,
            validated.correction(),
            &action.target,
            action.correction_root_id.as_deref(),
        )?;
        let now = checked_timestamp(clock()?.millis(), "now")?;
        let warnings = validated.warnings(now);
        let changed =
            action.warnings != warnings || action.demo_to_replace != context.demo_to_replace;
        let required = action.content.is_event()
            || needs_approval(context.demo_to_replace.as_ref(), &warnings);
        action.confirmation = action.confirmation.refresh(required, changed);
        action.warnings = warnings;
        action.demo_to_replace = context.demo_to_replace;
        if action.confirmation.is_pending(required) {
            return Ok(ManualOutcome::NeedsConfirmation(
                action.with_review_fingerprint()?,
            ));
        }

        let entity_id = new_id_at(&self.uuid_context, now)?;
        let is_demo = action.target.is_demo();
        let saved = write_action(&tx, validated, &entity_id, &action, now, app_version)?;
        let receipt = ManualReceipt {
            key: action.key,
            entity_id,
            root_id: saved.root_id,
            source: saved.source,
            content: action.content,
            at_ms: action.at_ms,
            logged_at_ms: now.millis(),
            is_demo,
            outbox_state: PulseOutboxState::at_save(is_demo),
        };
        store_receipt(&tx, &receipt.key, &fingerprint, &receipt, is_demo)?;
        tx.commit()?;
        Ok(ManualOutcome::Saved(receipt))
    }
}
