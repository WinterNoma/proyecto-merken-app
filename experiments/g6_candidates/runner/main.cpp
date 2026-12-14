#include "generation.hpp"
#include <nlohmann/json.hpp>

#include <windows.h>
#include <bcrypt.h>
#include <fcntl.h>
#include <io.h>
#include <share.h>

#include <cstdio>
#include <cstdlib>
#include <cwchar>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <limits>
#include <utility>

namespace {
using namespace g6;
using Json = nlohmann::json;
using File = std::unique_ptr<FILE, decltype(&std::fclose)>;
using Model = std::unique_ptr<llama_model, decltype(&llama_model_free)>;
constexpr size_t request_bytes = 128 * 1024;
constexpr size_t id_bytes = 128;

uint64_t model_size(std::wstring_view text) {
    uint64_t bytes = 0;
    if (!text.empty() && text.front() == L'+') text.remove_prefix(1);
    for (auto ch : text) {
        const unsigned digit = static_cast<unsigned>(ch - L'0');
        if (digit > 9 || bytes > (std::numeric_limits<uint64_t>::max() - digit) / 10) {
            throw Failure{"invalid_model_size"};
        }
        bytes = bytes * 10 + digit;
    }
    if (!bytes) throw Failure{"invalid_model_size"};
    return bytes;
}

void check_crypto(NTSTATUS status) {
    if (!BCRYPT_SUCCESS(status)) throw Failure{"model_hash_failed"};
}

template<class Feed>
std::string sha256(Feed feed) {
    BCRYPT_ALG_HANDLE provider = nullptr;
    check_crypto(BCryptOpenAlgorithmProvider(&provider, BCRYPT_SHA256_ALGORITHM, nullptr, 0));
    auto release = [](BCRYPT_ALG_HANDLE handle) { BCryptCloseAlgorithmProvider(handle, 0); };
    std::unique_ptr<void, decltype(release)> algorithm(provider, release);
    BCRYPT_HASH_HANDLE raw = nullptr;
    check_crypto(BCryptCreateHash(provider, &raw, nullptr, 0, nullptr, 0, 0));
    std::unique_ptr<void, decltype(&BCryptDestroyHash)> hash(raw, BCryptDestroyHash);
    feed([raw](UCHAR *data, size_t n) {
        check_crypto(BCryptHashData(raw, data, static_cast<ULONG>(n), 0));
    });
    UCHAR digest[32];
    check_crypto(BCryptFinishHash(raw, digest, sizeof digest, 0));
    constexpr auto hex = "0123456789abcdef";
    std::string value;
    for (auto byte : digest) {
        value += hex[byte >> 4];
        value += hex[byte & 15];
    }
    return value;
}

std::wstring model_sha256(FILE *file, uint64_t bytes) {
    auto value = sha256([&](auto update) {
        std::array<UCHAR, 65536> chunk;
        while (const auto n = std::fread(chunk.data(), 1, chunk.size(), file)) {
            if (n > bytes) throw Failure{"model_size_mismatch"};
            bytes -= n;
            update(chunk.data(), n);
        }
        if (std::ferror(file)) throw Failure{"model_read_invalid"};
        if (bytes) throw Failure{"model_size_mismatch"};
    });
    return std::wstring(value.begin(), value.end());
}

Json grammar_sha256(std::string &rules) {
    if (rules.empty()) return nullptr;
    return sha256([&](auto update) {
        update(reinterpret_cast<UCHAR *>(rules.data()), rules.size());
    });
}

File verified_file(const wchar_t *path, uint64_t bytes, std::wstring expected) {
    if (expected.size() != 64 ||
        expected.find_first_not_of(L"0123456789abcdefABCDEF") != std::wstring::npos) {
        throw Failure{"invalid_model_hash"};
    }
    File file(_wfsopen(path, L"rb", _SH_DENYWR), std::fclose);
    if (!file) throw Failure{"model_open_failed"};
    const auto fd = _fileno(file.get());
    const auto length = _filelengthi64(fd);
    if (GetFileType(reinterpret_cast<HANDLE>(_get_osfhandle(fd))) != FILE_TYPE_DISK ||
        length < 0 || static_cast<uint64_t>(length) != bytes) {
        throw Failure{"model_size_mismatch"};
    }
    if (_wcsicmp(model_sha256(file.get(), bytes).c_str(), expected.c_str()) != 0) {
        throw Failure{"model_hash_mismatch"};
    }
    if (_fseeki64(file.get(), 0, SEEK_SET)) throw Failure{"model_read_invalid"};
    return file;
}

struct Backend {
    Backend() {
        auto discard = [](ggml_log_level, const char *, void *) {};
        llama_log_set(discard, nullptr);
        ggml_log_set(discard, nullptr);
        llama_backend_init();
    }
    ~Backend() { llama_backend_free(); }
};

Model load_model(FILE *file) {
    std::unique_ptr<gguf_context, decltype(&gguf_free)> metadata(
        gguf_init_from_file_ptr(file, {true, nullptr}), gguf_free);
    if (!metadata) throw Failure{"model_metadata_invalid"};
    if (gguf_find_key(metadata.get(), "split.count") >= 0) throw Failure{"model_split_unsupported"};
    metadata.reset();
    if (_fseeki64(file, 0, SEEK_SET)) throw Failure{"model_read_invalid"};
    auto params = llama_model_default_params();
    params.n_gpu_layers = 0;
    Model model(llama_model_load_from_file_ptr(file, params), llama_model_free);
    if (!model || !llama_model_get_vocab(model.get()) ||
        llama_vocab_n_tokens(llama_model_get_vocab(model.get())) <= 0) {
        throw Failure{"model_load_failed"};
    }
    return model;
}

std::string grammar_rules() {
    wchar_t *value = nullptr;
    size_t length = 0;
    if (_wdupenv_s(&value, &length, L"PULSYS_G6_GRAMMAR")) throw Failure{"invalid_grammar"};
    std::unique_ptr<wchar_t, decltype(&std::free)> path(value, std::free);
    if (!path) return {};
    std::ifstream file(std::filesystem::path(path.get()), std::ios::binary);
    std::string rules;
    char ch;
    while (file.get(ch)) {
        if (ch == '\0' || rules.size() >= request_bytes) throw Failure{"invalid_grammar"};
        if (ch == '\r' && file.peek() == '\n') continue;
        rules += ch == '\r' ? '\n' : ch;
    }
    if (!file.eof() || file.bad() || rules.empty()) throw Failure{"invalid_grammar"};
    return rules;
}

struct Request {
    Json id = nullptr;
    std::string prompt;
    const char *error = nullptr;
};

Request parse(const std::string &line) {
    if (line.size() > request_bytes) return {nullptr, {}, "line_too_large"};
    if (line.find('\0') != std::string::npos || line.compare(0, 3, "\xef\xbb\xbf") == 0) {
        return {nullptr, {}, "invalid_json"};
    }
    int ids = 0, keys = 0;
    auto count_keys = [&](int depth, Json::parse_event_t event, Json &item) {
        if (depth >= 128) throw Failure{"invalid_json"};
        if (depth == 1 && event == Json::parse_event_t::key) {
            ++keys;
            if (item == "id") ++ids;
        }
        return true;
    };
    Json data;
    try {
        data = Json::parse(line, count_keys, false);
    } catch (const Failure &error) {
        return {nullptr, {}, error.code};
    }
    if (data.is_discarded()) return {nullptr, {}, "invalid_json"};
    if (!data.is_object() || ids != 1 || !data.at("id").is_string()) {
        return {nullptr, {}, "invalid_request"};
    }
    const auto &id = data.at("id").get_ref<const std::string &>();
    if (id.empty() || id.size() > id_bytes) return {nullptr, {}, "invalid_request"};
    if (keys != 2 || !data.contains("prompt") || !data.at("prompt").is_string()) {
        return {id, {}, "invalid_request"};
    }
    return {id, data.at("prompt").get<std::string>(), nullptr};
}

Json time_or_null(std::optional<double> value) {
    return value ? Json(*value) : Json(nullptr);
}

Json extract(const Request &request, llama_model *model, const std::string &rules) {
    Generation result;
    result.error = request.error;
    if (!result.error) {
        try {
            generate(model, rules, request.prompt, result);
        } catch (const Failure &failure) {
            result.error = failure.code;
            if (std::string_view(failure.code) == "timeout") result.finish = "timeout";
        } catch (...) {
            result.error = "decode_failed";
        }
    }
    const auto duration = elapsed_ms(result.start);
    return {{"id", request.id}, {"output", std::move(result.output)}, {"finish", result.finish},
            {"input_tokens", result.input_tokens}, {"output_tokens", result.output_tokens},
            {"first_sample_ms", time_or_null(result.first_sample_ms)},
            {"last_sample_ms", time_or_null(result.last_sample_ms)},
            {"ttft_ms", time_or_null(result.ttft_ms)}, {"elapsed_ms", duration},
            {"last_token_ms", time_or_null(result.last_token_ms)},
            {"error", result.error ? Json(result.error) : Json(nullptr)}};
}

bool read_line(std::string &line) {
    line.clear();
    char ch;
    while (std::cin.get(ch)) {
        if (ch == '\n') return true;
        if (line.size() <= request_bytes) line += ch;
    }
    if (!std::cin.eof() || std::cin.bad()) throw Failure{"input_failed"};
    return !line.empty();
}

void send(Json response) {
    std::string line = response.dump();
    if (line.size() >= response_bytes) {
        response["output"] = "";
        response["finish"] = "error";
        response["error"] = "output_too_large";
        response["ttft_ms"] = response["last_token_ms"] = nullptr;
        line = response.dump();
    }
    if (!(std::cout << line << '\n' << std::flush)) throw Failure{"output_failed"};
}

void run(int argc, wchar_t **argv) {
    if (argc != 5 || std::wstring_view(argv[1]) != L"extract") {
        throw Failure{"usage: g6-candidates-runner extract <path.gguf> <bytes> <sha256>"};
    }
    if (_setmode(_fileno(stdin), _O_BINARY) == -1 || _setmode(_fileno(stdout), _O_BINARY) == -1) {
        throw Failure{"stream_setup_failed"};
    }
    std::cin.tie(nullptr);
    auto rules = grammar_rules();
    const auto grammar_hash = grammar_sha256(rules);
    const auto bytes = model_size(argv[3]);
    const auto verify_start = Clock::now();
    auto file = verified_file(argv[2], bytes, argv[4]);
    const auto verify_ms = elapsed_ms(verify_start);
    const auto load_start = Clock::now();
    Backend backend;
    auto model = load_model(file.get());
    make_grammar(llama_model_get_vocab(model.get()), rules);
    make_context(model.get());
    send({{"ready", true}, {"grammar_sha256", grammar_hash},
          {"verify_ms", verify_ms}, {"load_ms", elapsed_ms(load_start)}});
    std::string line;
    while (read_line(line)) send(extract(parse(line), model.get(), rules));
}
}

int wmain(int argc, wchar_t **argv) {
    try {
        run(argc, argv);
        return 0;
    } catch (const g6::Failure &failure) {
        std::cerr << "g6-runner: " << failure.code << '\n';
    } catch (...) {
        std::cerr << "g6-runner: native_failure\n";
    }
    return 1;
}
