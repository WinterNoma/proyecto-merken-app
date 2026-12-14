#pragma once

#include <llama.h>

#include <algorithm>
#include <array>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <memory>
#include <optional>
#include <string>
#include <string_view>
#include <vector>

namespace g6 {
using Clock = std::chrono::steady_clock;
using Context = std::unique_ptr<llama_context, decltype(&llama_free)>;
using Sampler = std::unique_ptr<llama_sampler, decltype(&llama_sampler_free)>;
constexpr int32_t context_tokens = 4096;
constexpr int32_t output_limit = 384;
constexpr uint32_t batch_tokens = 512;
constexpr size_t response_bytes = 1 << 20;
constexpr auto timeout = std::chrono::seconds(90);

struct Failure {
    const char *code;
};

inline double elapsed_ms(Clock::time_point start) {
    return std::chrono::duration<double, std::milli>(Clock::now() - start).count();
}

inline bool expired(void *start) noexcept {
    return Clock::now() - *static_cast<const Clock::time_point *>(start) >= timeout;
}

inline Context make_context(llama_model *model, Clock::time_point *start = nullptr) {
    auto params = llama_context_default_params();
    params.n_ctx = context_tokens;
    params.n_batch = params.n_ubatch = batch_tokens;
    params.n_threads = params.n_threads_batch = 4;
    params.offload_kqv = params.op_offload = false;
    if (start) {
        params.abort_callback = expired;
        params.abort_callback_data = start;
    }
    Context context(llama_init_from_model(model, params), llama_free);
    if (!context) throw Failure{"context_creation_failed"};
    return context;
}

inline Sampler make_grammar(const llama_vocab *vocab, const std::string &rules) {
    if (rules.empty()) return Sampler(nullptr, llama_sampler_free);
    Sampler grammar(llama_sampler_init_grammar(vocab, rules.c_str(), "root"), llama_sampler_free);
    if (!grammar) throw Failure{"invalid_grammar"};
    return grammar;
}

class Sampling {
    Sampler grammar;
    Sampler greedy{llama_sampler_init_greedy(), llama_sampler_free};
    std::vector<llama_token_data> tokens;

    std::optional<llama_token> select(llama_token_data *data, size_t count) {
        llama_token_data_array candidates{data, count, -1, false};
        if (grammar) llama_sampler_apply(grammar.get(), &candidates);
        llama_sampler_apply(greedy.get(), &candidates);
        if (candidates.selected < 0 || size_t(candidates.selected) >= candidates.size) return {};
        const auto &choice = candidates.data[candidates.selected];
        if (!std::isfinite(choice.logit)) return {};
        return choice.id;
    }

    std::optional<llama_token> best_prefix() {
        std::array<llama_token_data, 64> prefix;
        auto end = std::partial_sort_copy(tokens.begin(), tokens.end(), prefix.begin(), prefix.end(),
            [](auto a, auto b) { return a.logit != b.logit ? a.logit > b.logit : a.id < b.id; });
        std::sort(prefix.begin(), end, [](auto a, auto b) { return a.id < b.id; });
        return select(prefix.data(), static_cast<size_t>(end - prefix.begin()));
    }

public:
    Sampling(const llama_vocab *vocab, const std::string &rules)
        : grammar(make_grammar(vocab, rules)), tokens(llama_vocab_n_tokens(vocab)) {
        if (!greedy || tokens.empty()) throw Failure{"no_valid_output_token"};
    }

    llama_token next(llama_context *ctx) {
        const float *logits = llama_get_logits_ith(ctx, -1);
        if (!logits) throw Failure{"invalid_batch_index"};
        bool finite = true;
        for (size_t i = 0; i < tokens.size(); ++i) {
            tokens[i] = {static_cast<llama_token>(i), logits[i], 0.0f};
            finite = finite && std::isfinite(logits[i]);
        }
        if (grammar && finite) {
            if (auto token = best_prefix()) return *token;
        }
        auto chosen = select(tokens.data(), tokens.size());
        if (!chosen) throw Failure{"no_valid_output_token"};
        return *chosen;
    }

    void accept(llama_token token) {
        if (grammar) llama_sampler_accept(grammar.get(), token);
    }
};

inline std::string piece(const llama_vocab *vocab, llama_token token) {
    const auto attrs = llama_vocab_get_attr(vocab, token);
    if (attrs & (LLAMA_TOKEN_ATTR_CONTROL | LLAMA_TOKEN_ATTR_UNKNOWN)) {
        throw Failure{"unexpected_output_token"};
    }
    std::string bytes(256, '\0');
    int32_t size = llama_token_to_piece(vocab, token, bytes.data(), 256, 0, false);
    if (size < 0 && size >= -static_cast<int32_t>(response_bytes)) {
        bytes.resize(-size);
        size = llama_token_to_piece(vocab, token, bytes.data(), -size, 0, false);
    }
    if (size < 0) throw Failure{"unexpected_output_token"};
    bytes.resize(size);
    return bytes;
}

inline size_t valid_prefix(std::string_view bytes, bool &invalid) {
    size_t i = 0;
    while (i < bytes.size()) {
        const auto lead = static_cast<unsigned char>(bytes[i]);
        if (lead < 0x80) {
            ++i;
            continue;
        }
        if (lead < 0xc2 || lead > 0xf4) {
            invalid = true;
            return i;
        }
        const size_t length = lead < 0xe0 ? 2 : lead < 0xf0 ? 3 : 4;
        for (size_t j = 1; j < length; ++j) {
            if (i + j == bytes.size()) return i;
            const auto byte = static_cast<unsigned char>(bytes[i + j]);
            const bool out_of_range = j == 1 &&
                ((lead == 0xe0 && byte < 0xa0) || (lead == 0xed && byte > 0x9f) ||
                 (lead == 0xf0 && byte < 0x90) || (lead == 0xf4 && byte > 0x8f));
            if ((byte & 0xc0) != 0x80 || out_of_range) {
                invalid = true;
                return i;
            }
        }
        i += length;
    }
    return i;
}

struct Generation {
    Clock::time_point start = Clock::now();
    std::string output, pending;
    int64_t input_tokens = 0;
    int32_t output_tokens = 0;
    std::optional<double> first_sample_ms, last_sample_ms;
    std::optional<double> ttft_ms, last_token_ms;
    const char *finish = "error";
    const char *error = nullptr;

    void check_time() {
        if (expired(&start)) throw Failure{"timeout"};
    }

    void append(const std::string &bytes) {
        if (output.size() + pending.size() + bytes.size() > response_bytes) {
            throw Failure{"output_too_large"};
        }
        pending += bytes;
        bool invalid = false;
        size_t length = valid_prefix(pending, invalid);
        if (length) {
            output.append(pending, 0, length);
            pending.erase(0, length);
            last_token_ms = elapsed_ms(start);
            if (!ttft_ms) ttft_ms = last_token_ms;
        }
        if (invalid) throw Failure{"invalid_output_utf8"};
    }

    void complete(const char *outcome) {
        finish = outcome;
        if (!pending.empty()) error = "incomplete_output_utf8";
    }
};

class Decoder {
    Generation &result;
    Context context;
    std::unique_ptr<llama_batch_ext, decltype(&llama_batch_ext_free)> batch;
    uint32_t capacity;
    llama_pos position = 0;

public:
    Decoder(llama_model *model, Generation &turn)
        : result(turn), context(make_context(model, &turn.start)),
          batch(llama_batch_ext_init(context.get()), llama_batch_ext_free),
          capacity(std::min(batch_tokens, llama_n_batch(context.get()))) {
        if (!batch || !capacity) throw Failure{"invalid_batch_size"};
    }

    void evaluate(const llama_token *tokens, uint32_t count) {
        for (uint32_t offset = 0; offset < count; offset += capacity) {
            result.check_time();
            llama_batch_ext_clear(batch.get());
            for (auto i = offset; i < std::min(count, offset + capacity); ++i) {
                const auto idx = llama_batch_ext_add_token(batch.get(), 0, tokens[i]);
                if (idx < 0 || !llama_batch_ext_set_pos(batch.get(), idx, &position) ||
                    !llama_batch_ext_set_output_logits(batch.get(), idx, i + 1 == count)) {
                    throw Failure{"batch_add_failed"};
                }
                ++position;
            }
            const auto status = llama_process(context.get(), LLAMA_PROCESS_TYPE_DECODE, batch.get());
            result.check_time();
            if (status != 0) throw Failure{"decode_failed"};
        }
    }

    llama_token sample(Sampling &sampling) {
        result.check_time();
        const auto token = sampling.next(context.get());
        result.check_time();
        return token;
    }
};

inline void generate(llama_model *model, const std::string &rules,
                     const std::string &prompt, Generation &result) {
    auto *vocab = llama_model_get_vocab(model);
    std::array<llama_token, context_tokens> tokens;
    const int32_t n = llama_tokenize(vocab, prompt.data(), static_cast<int32_t>(prompt.size()),
        tokens.data(), context_tokens, llama_vocab_get_add_bos(vocab), true);
    result.input_tokens = n < 0 ? -int64_t(n) : n;
    result.check_time();
    if (n == 0) throw Failure{"empty_prompt_tokens"};
    if (n < 0 || n > context_tokens - output_limit) throw Failure{"context_exceeded"};
    Sampling sampling(vocab, rules);
    Decoder decoder(model, result);
    decoder.evaluate(tokens.data(), n);
    for (;;) {
        const auto token = decoder.sample(sampling);
        const auto sampled_ms = elapsed_ms(result.start);
        if (llama_vocab_is_eog(vocab, token)) return result.complete("eog");
        if (result.output_tokens == output_limit) return result.complete("limit");
        ++result.output_tokens;
        if (!result.first_sample_ms) result.first_sample_ms = sampled_ms;
        result.last_sample_ms = sampled_ms;
        result.append(piece(vocab, token));
        sampling.accept(token);
        decoder.evaluate(&token, 1);
    }
}
}
