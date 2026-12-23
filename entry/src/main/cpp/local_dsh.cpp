#include <atomic>
#include <cstdlib>
#include <dlfcn.h>
#include <hilog/log.h>
#include <string>
#include <thread>
#include <vector>

#include "napi/native_api.h"

namespace {
using NodeStart = int (*)(int, char **);
std::atomic<int> runtimeState{0}; // 0: idle, 1: running, 2: exited

napi_value Number(napi_env env, int number) {
    napi_value result = nullptr;
    napi_create_int32(env, number, &result);
    return result;
}

bool ReadPath(napi_env env, napi_value value, std::string &path) {
    size_t length = 0;
    if (napi_get_value_string_utf8(env, value, nullptr, 0, &length) != napi_ok ||
        length == 0 || length > 4096) {
        return false;
    }
    std::vector<char> buffer(length + 1);
    if (napi_get_value_string_utf8(env, value, buffer.data(), buffer.size(), &length) != napi_ok) {
        return false;
    }
    path.assign(buffer.data(), length);
    return path.front() == '/' && path.find('\0') == std::string::npos;
}

napi_value StartLocalDsh(napi_env env, napi_callback_info info) {
    napi_value arguments[2] = {};
    size_t count = 2;
    napi_get_cb_info(env, info, &count, arguments, nullptr, nullptr);
    std::string script;
    std::string home;
    if (count != 2 || !ReadPath(env, arguments[0], script) || !ReadPath(env, arguments[1], home)) {
        return Number(env, -1);
    }
    int expected = 0;
    if (!runtimeState.compare_exchange_strong(expected, 1)) return Number(env, expected);

    // Load the signed copy from the application's packaged native library directory.
    void *library = dlopen("libnode.so", RTLD_NOW | RTLD_GLOBAL);
    if (library == nullptr) {
        library = dlopen("/data/storage/el1/bundle/libs/arm64/libnode.so", RTLD_NOW | RTLD_GLOBAL);
    }
    const auto start = library == nullptr ? nullptr :
        reinterpret_cast<NodeStart>(dlsym(library, "_ZN4node5StartEiPPc"));
    if (start == nullptr) {
        OH_LOG_Print(LOG_APP, LOG_ERROR, 0x0D51, "PureTalkDSH", "Embedded Node.js could not be loaded");
        runtimeState.store(0);
        return Number(env, -2);
    }
    try {
        std::thread([start, script, home]() {
            setenv("UV_USE_IO_URING", "0", 1);
            std::vector<std::string> args = {"node", "--jitless", "--expose-internals", script, home};
            std::vector<char *> argv;
            for (auto &arg : args) argv.push_back(&arg[0]);
            argv.push_back(nullptr);
            const int exitCode = start(static_cast<int>(args.size()), argv.data());
            OH_LOG_Print(LOG_APP, LOG_INFO, 0x0D51, "PureTalkDSH", "Embedded Node.js exited with code %{public}d", exitCode);
            runtimeState.store(2);
        }).detach();
    } catch (...) {
        runtimeState.store(0);
        return Number(env, -3);
    }
    return Number(env, 1);
}

napi_value LocalDshState(napi_env env, napi_callback_info) {
    return Number(env, runtimeState.load());
}
} // namespace

void RegisterLocalDsh(napi_env env, napi_value exports) {
    const napi_property_descriptor functions[] = {
        {"startLocalDsh", nullptr, StartLocalDsh, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"localDshState", nullptr, LocalDshState, nullptr, nullptr, nullptr, napi_default, nullptr},
    };
    napi_define_properties(env, exports, sizeof(functions) / sizeof(functions[0]), functions);
}
