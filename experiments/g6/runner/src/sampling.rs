use std::cmp::{Ordering, Reverse};
use std::collections::BinaryHeap;

use llama_cpp_2::context::LlamaContext;
use llama_cpp_2::sampling::LlamaSampler;
use llama_cpp_2::token::LlamaToken;
use llama_cpp_2::token::data::LlamaTokenData;
use llama_cpp_2::token::data_array::LlamaTokenDataArray;

const PREFIX_SIZE: usize = 64;

pub enum Sampling {
    FullVocabulary,
    ExactPrefix,
}

impl Sampling {
    pub fn sample(
        &self,
        context: &LlamaContext<'_>,
        logits_index: i32,
        grammar: &mut LlamaSampler,
        greedy: &mut LlamaSampler,
    ) -> Option<LlamaToken> {
        let mut choose = |candidates: &mut LlamaTokenDataArray| {
            grammar.apply(candidates);
            select_greedy(candidates, greedy)
        };
        match self {
            Self::FullVocabulary => choose(&mut context.token_data_array_ith(logits_index)),
            Self::ExactPrefix => {
                sample_exact_prefix(context.get_logits_ith(logits_index), choose, || {
                    context.token_data_array_ith(logits_index)
                })
            }
        }
    }
}

fn select_greedy(
    candidates: &mut LlamaTokenDataArray,
    greedy: &mut LlamaSampler,
) -> Option<LlamaToken> {
    greedy.apply(candidates);
    candidates
        .selected
        .and_then(|index| candidates.data.get(index))
        .filter(|token| token.logit().is_finite())
        .map(LlamaTokenData::id)
}

fn sample_exact_prefix(
    logits: &[f32],
    mut choose: impl FnMut(&mut LlamaTokenDataArray) -> Option<LlamaToken>,
    full_vocabulary: impl FnOnce() -> LlamaTokenDataArray,
) -> Option<LlamaToken> {
    // In the llama-cpp-2 0.1.161 backend, grammar apply masks each token independently of its peers.
    if let Some(mut prefix) = highest_logits(logits)
        && let Some(token) = choose(&mut prefix)
    {
        return Some(token);
    }
    choose(&mut full_vocabulary())
}

#[derive(PartialEq)]
struct RankedToken {
    id: i32,
    logit: f32,
}

impl Eq for RankedToken {}

impl PartialOrd for RankedToken {
    fn partial_cmp(&self, other: &Self) -> Option<Ordering> {
        Some(self.cmp(other))
    }
}

impl Ord for RankedToken {
    fn cmp(&self, other: &Self) -> Ordering {
        self.logit
            .partial_cmp(&other.logit)
            .unwrap_or(Ordering::Equal)
            .then_with(|| other.id.cmp(&self.id))
    }
}

fn highest_logits(logits: &[f32]) -> Option<LlamaTokenDataArray> {
    let mut best = BinaryHeap::with_capacity(PREFIX_SIZE);
    for (id, &logit) in (0_i32..).zip(logits) {
        if !logit.is_finite() {
            return None;
        }
        let candidate = Reverse(RankedToken { id, logit });
        if best.len() < PREFIX_SIZE {
            best.push(candidate);
        } else if let Some(mut weakest) = best.peek_mut()
            && candidate < *weakest
        {
            *weakest = candidate;
        }
    }
    if best.is_empty() {
        return None;
    }
    let mut ranked = best.into_vec();
    // Native greedy keeps the first candidate at equal logits, including signed zero.
    ranked.sort_unstable_by_key(|Reverse(candidate)| candidate.id);
    Some(LlamaTokenDataArray::from_iter(
        ranked.into_iter().map(|Reverse(candidate)| {
            LlamaTokenData::new(LlamaToken::new(candidate.id), candidate.logit, 0.0)
        }),
        false,
    ))
}

#[cfg(test)]
mod tests {
    use llama_cpp_2::sampling::LlamaSampler;
    use llama_cpp_2::token::LlamaToken;
    use llama_cpp_2::token::data::LlamaTokenData;
    use llama_cpp_2::token::data_array::LlamaTokenDataArray;

    use super::{PREFIX_SIZE, sample_exact_prefix, select_greedy};

    fn all_candidates(logits: &[f32]) -> LlamaTokenDataArray {
        LlamaTokenDataArray::from_iter(
            (0_i32..)
                .zip(logits)
                .map(|(id, logit)| LlamaTokenData::new(LlamaToken::new(id), *logit, 0.0)),
            false,
        )
    }

    fn compare(
        logits: &[f32],
        allowed: impl Fn(i32) -> bool,
        expected_sizes: &[usize],
    ) -> Option<LlamaToken> {
        let mut greedy = LlamaSampler::greedy();
        let mut observed_sizes = Vec::new();
        let mut choose = |candidates: &mut LlamaTokenDataArray| {
            observed_sizes.push(candidates.data.len());
            for candidate in &mut candidates.data {
                if !allowed(candidate.id().0) {
                    candidate.set_logit(f32::NEG_INFINITY);
                }
            }
            select_greedy(candidates, &mut greedy)
        };
        let selected = sample_exact_prefix(logits, &mut choose, || all_candidates(logits));
        let reference = choose(&mut all_candidates(logits));
        assert_eq!(observed_sizes.pop(), Some(logits.len()));
        assert_eq!(selected, reference);
        assert_eq!(observed_sizes, expected_sizes);
        selected
    }

    #[test]
    fn exact_prefix_matches_native_greedy_across_ties_and_changing_ranks() {
        let mut logits = vec![0.0; PREFIX_SIZE + 16];
        if let Some(first) = logits.first_mut() {
            *first = -0.0;
        }
        assert_eq!(
            compare(&logits, |_| true, &[PREFIX_SIZE]),
            Some(LlamaToken::new(0))
        );
        assert_eq!(
            compare(&logits, |id| id >= 63, &[PREFIX_SIZE]),
            Some(LlamaToken::new(63))
        );

        for (logit, row) in logits.iter_mut().zip(0_i16..) {
            *logit = f32::from(row * 7 % 17);
        }
        for divisor in 2..=6 {
            compare(&logits, |id| id % divisor == 0, &[PREFIX_SIZE]);
        }
    }

    #[test]
    fn exact_prefix_falls_back_to_a_valid_token_beyond_the_cutoff() {
        let logits: Vec<f32> = (0_i16..128).rev().map(f32::from).collect();
        assert_eq!(
            compare(&logits, |id| id >= 72, &[PREFIX_SIZE, logits.len()]),
            Some(LlamaToken::new(72))
        );
        assert_eq!(
            compare(&logits, |_| false, &[PREFIX_SIZE, logits.len()]),
            None
        );
    }

    #[test]
    fn nonfinite_logits_use_original_sampler_order_and_comparison() {
        for nonfinite in [f32::INFINITY, f32::NEG_INFINITY, f32::NAN] {
            let logits = [nonfinite, 12.0, 14.0];
            compare(&logits, |_| true, &[logits.len()]);
        }
    }
}
