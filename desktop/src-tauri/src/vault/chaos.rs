// src-tauri/src/vault/chaos.rs
// The Chaos Engine tracks a user-defined sequence of vault actions.
// The sequence is fixed at vault creation and cannot be changed.
//
// Each step is a REAL action against the vault (see TieredVault::
// execute_action): swaps physically exchange two tiers' storage positions,
// wipes irreversibly destroy that tier's entries, unlock steps are
// presentation bookends. The sequence is executed in order by the duress
// trigger (see trigger_duress_sequence in main.rs).

use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ChaosStep {
    UnlockLow,
    UnlockMid,
    UnlockHigh,
    WipeLow,
    WipeMid,
    WipeHigh,
    SwapLowHigh,
    SwapMidHigh,
    SwapLowMid,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ChaosResult {
    /// Action had no relation to sequence
    NoEffect,
    /// First step of sequence matched, sequence now tracking
    SequenceStarted,
    /// Nth step matched, still waiting for more
    StepMatched,
    /// Wrong step entered, sequence aborted silently
    SequenceAborted,
    /// Full sequence complete, the action that completed it executes now
    SwapTiers,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ChaosEngine {
    /// The secret sequence defined at vault creation (immutable after)
    sequence: Vec<ChaosStep>,
    #[serde(skip)]
    current_step: usize,
    #[serde(skip)]
    in_sequence: bool,
}

impl ChaosEngine {
    pub fn new(sequence: Vec<ChaosStep>) -> Self {
        // An empty sequence used to panic here (assert!), which made the
        // duress path crash: trigger_duress_unlock builds a fresh vault with
        // an empty sequence and ChaosEngine::new asserted on it. An empty
        // sequence is simply "nothing to track", feed() below guards for
        // it, so construct leniently instead of panicking in release builds
        // (release profile sets panic=abort, so an assert here is a hard
        // process death mid-unlock).
        Self {
            sequence,
            current_step: 0,
            in_sequence: false,
        }
    }

    /// Default sequence: UnlockMid -> WipeLow -> UnlockHigh
    pub fn default_sequence() -> Self {
        Self::new(vec![
            ChaosStep::UnlockMid,
            ChaosStep::WipeLow,
            ChaosStep::UnlockHigh,
        ])
    }

    /// Feed an action into the engine.
    /// Returns a ChaosResult, caller never learns whether a sequence is active.
    pub fn feed(&mut self, action: &ChaosStep) -> ChaosResult {
        if self.sequence.is_empty() {
            // Empty sequence: nothing can ever match. See new(), this
            // used to be a guaranteed index-out-of-bounds panic.
            return ChaosResult::NoEffect;
        }
        if !self.in_sequence {
            if action == &self.sequence[0] {
                if self.sequence.len() == 1 {
                    return ChaosResult::SwapTiers;
                }
                self.in_sequence = true;
                self.current_step = 1;
                return ChaosResult::SequenceStarted;
            }
            return ChaosResult::NoEffect;
        }

        // We are in the middle of a sequence
        if action == &self.sequence[self.current_step] {
            self.current_step += 1;
            if self.current_step == self.sequence.len() {
                // Full sequence complete
                self.reset();
                return ChaosResult::SwapTiers;
            }
            return ChaosResult::StepMatched;
        }

        // Wrong step, abort silently
        self.reset();
        ChaosResult::SequenceAborted
    }

    pub fn reset(&mut self) {
        self.current_step = 0;
        self.in_sequence = false;
    }

    pub fn sequence_len(&self) -> usize {
        self.sequence.len()
    }

    /// Expose the sequence only for vault creation/export, never over IPC.
    pub fn sequence(&self) -> &[ChaosStep] {
        &self.sequence
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_full_sequence_triggers_swap() {
        let mut engine = ChaosEngine::new(vec![
            ChaosStep::UnlockMid,
            ChaosStep::WipeLow,
            ChaosStep::UnlockHigh,
        ]);

        assert_eq!(
            engine.feed(&ChaosStep::UnlockMid),
            ChaosResult::SequenceStarted
        );
        assert_eq!(engine.feed(&ChaosStep::WipeLow), ChaosResult::StepMatched);
        assert_eq!(engine.feed(&ChaosStep::UnlockHigh), ChaosResult::SwapTiers);
    }

    #[test]
    fn test_wrong_step_aborts() {
        let mut engine = ChaosEngine::default_sequence();
        engine.feed(&ChaosStep::UnlockMid);
        assert_eq!(
            engine.feed(&ChaosStep::UnlockHigh),
            ChaosResult::SequenceAborted
        );
        assert!(!engine.in_sequence);
    }

    #[test]
    fn test_unrelated_action_no_effect() {
        let mut engine = ChaosEngine::default_sequence();
        assert_eq!(engine.feed(&ChaosStep::WipeMid), ChaosResult::NoEffect);
    }
}
