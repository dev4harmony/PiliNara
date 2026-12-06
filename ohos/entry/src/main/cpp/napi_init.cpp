#include <napi/native_api.h>

#include <string>

std::string RemuxFiles(const std::string &videoPath, const std::string &audioPath, const std::string &outPath);

namespace {

std::string GetString(napi_env env, napi_value v)
{
    size_t len = 0;
    napi_get_value_string_utf8(env, v, nullptr, 0, &len);
    std::string s(len, '\0');
    napi_get_value_string_utf8(env, v, s.data(), len + 1, &len);
    return s;
}

struct Context {
    napi_async_work work = nullptr;
    napi_deferred deferred = nullptr;
    std::string videoPath;
    std::string audioPath;
    std::string outPath;
    std::string error;
};

void Execute(napi_env env, void *data)
{
    (void)env;
    auto *ctx = static_cast<Context *>(data);
    ctx->error = RemuxFiles(ctx->videoPath, ctx->audioPath, ctx->outPath);
}

void Complete(napi_env env, napi_status status, void *data)
{
    (void)status;
    auto *ctx = static_cast<Context *>(data);
    napi_value result = nullptr;
    if (ctx->error.empty()) {
        napi_get_undefined(env, &result);
        napi_resolve_deferred(env, ctx->deferred, result);
    } else {
        napi_create_string_utf8(env, ctx->error.c_str(), NAPI_AUTO_LENGTH, &result);
        napi_reject_deferred(env, ctx->deferred, result);
    }
    napi_delete_async_work(env, ctx->work);
    delete ctx;
}

napi_value Remux(napi_env env, napi_callback_info info)
{
    size_t argc = 3;
    napi_value argv[3] = {nullptr};
    napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);

    napi_value promise = nullptr;
    if (argc < 3) {
        napi_deferred deferred = nullptr;
        napi_create_promise(env, &deferred, &promise);
        napi_value msg = nullptr;
        napi_create_string_utf8(env, "remux expects (videoPath, audioPath, outPath)", NAPI_AUTO_LENGTH, &msg);
        napi_reject_deferred(env, deferred, msg);
        return promise;
    }

    auto *ctx = new Context();
    ctx->videoPath = GetString(env, argv[0]);
    ctx->audioPath = GetString(env, argv[1]);
    ctx->outPath = GetString(env, argv[2]);

    napi_create_promise(env, &ctx->deferred, &promise);
    napi_value name = nullptr;
    napi_create_string_utf8(env, "avremux", NAPI_AUTO_LENGTH, &name);
    napi_create_async_work(env, nullptr, name, Execute, Complete, ctx, &ctx->work);
    napi_queue_async_work(env, ctx->work);
    return promise;
}

} // namespace

EXTERN_C_START
static napi_value Init(napi_env env, napi_value exports)
{
    napi_property_descriptor desc[] = {
        {"remux", nullptr, Remux, nullptr, nullptr, nullptr, napi_default, nullptr},
    };
    napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc);
    return exports;
}
EXTERN_C_END

static napi_module avRemuxModule = {
    .nm_version = 1,
    .nm_flags = 0,
    .nm_filename = nullptr,
    .nm_register_func = Init,
    .nm_modname = "avremux",
    .nm_priv = nullptr,
    .reserved = {0},
};

extern "C" __attribute__((constructor)) void RegisterAvRemux()
{
    napi_module_register(&avRemuxModule);
}
