cmake_minimum_required(VERSION 3.20)
project(g6_candidates LANGUAGES C CXX)

if(NOT WIN32 OR NOT MSVC)
    message(FATAL_ERROR "This runner requires Windows and MSVC")
endif()

set(LLAMA_SOURCE_DIR "" CACHE PATH "Local llama.cpp at e4b620af19f02960dea7a3a81de7c5805aa3a333 with Aion")
if(NOT EXISTS "${LLAMA_SOURCE_DIR}/vendor/nlohmann/json.hpp")
    message(FATAL_ERROR "Set LLAMA_SOURCE_DIR to a complete local llama.cpp source tree")
endif()

set(aion_patch_sha256 "68c01a53f8051b8514865d81cbfd675f592b3fe49652dbc307416922c8d24746")
function(verify_llama_source relative expected)
    set(path "${LLAMA_SOURCE_DIR}/${relative}")
    set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${path}")
    if(EXISTS "${path}")
        file(READ "${path}" source)
        string(REPLACE "\r\n" "\n" source "${source}")
        string(SHA256 actual "${source}")
        if(actual STREQUAL expected)
            return()
        endif()
    endif()
    message(FATAL_ERROR
        "Missing or unexpected ${relative}. Expected llama.cpp e4b620af19f02960dea7a3a81de7c5805aa3a333 "
        "with Aion patch SHA256 ${aion_patch_sha256}")
endfunction()

verify_llama_source(include/llama.h 81de282d3c3a6e74f876c5954749efc9aabd3dd3fd3014479d5194cb4381298b)
verify_llama_source(src/llama-arch.cpp db0856f56c90cb0b093e6e958114f9a4765852632281cc0e3e58bcb9bc044ed4)
verify_llama_source(src/llama-arch.h 1e83a0c5ada0272003ac445aae3de8f4a47c5d6c4e0c6b38b3db247382bd1b68)
verify_llama_source(src/llama-model.cpp 83a4e4bc7fa15e4b09b9b6d9236ea6095c6a30cd575a8b93484e82207b9fd970)
verify_llama_source(src/models/aion.cpp ba891ee925ebbb4a5575b9a3992b4ef04461f259976233d282b65b81d8caec60)
verify_llama_source(src/models/models.h 754cb35760de32157f83f40f0b9b547440eb6fdf495e44be9872f36566c2ac81)

set(FETCHCONTENT_FULLY_DISCONNECTED ON CACHE BOOL "" FORCE)
foreach(feature IN ITEMS
    BUILD_SHARED_LIBS LLAMA_USE_SYSTEM_GGML LLAMA_BUILD_COMMON LLAMA_BUILD_TESTS
    LLAMA_BUILD_TOOLS LLAMA_BUILD_EXAMPLES LLAMA_BUILD_SERVER LLAMA_BUILD_APP
    LLAMA_BUILD_UI LLAMA_USE_PREBUILT_UI LLAMA_BUILD_MTMD LLAMA_CONNECT
    LLAMA_OPENSSL LLAMA_SUBPROCESS LLAMA_LLGUIDANCE GGML_BACKEND_DL GGML_RPC
    GGML_CUDA GGML_VULKAN GGML_SYCL GGML_HIP GGML_OPENCL GGML_BLAS GGML_OPENMP
    GGML_OPENMP_FETCH GGML_CPU_KLEIDIAI GGML_BUILD_TESTS GGML_BUILD_EXAMPLES)
    set(${feature} OFF CACHE BOOL "" FORCE)
endforeach()
set(GGML_CPU ON CACHE BOOL "" FORCE)
add_subdirectory("${LLAMA_SOURCE_DIR}" llama EXCLUDE_FROM_ALL)

add_executable(g6-candidates-runner main.cpp)
target_compile_features(g6-candidates-runner PRIVATE cxx_std_17)
target_compile_options(g6-candidates-runner PRIVATE /utf-8 /W4 /EHsc)
target_compile_definitions(g6-candidates-runner PRIVATE WIN32_LEAN_AND_MEAN NOMINMAX)
target_link_libraries(g6-candidates-runner PRIVATE llama vendor::nlohmann bcrypt)
