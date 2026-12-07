#include <android/bitmap.h>
#include <jni.h>
#include <stdint.h>
#include <stdlib.h>
#include <cstring>
#include <string>

#include <mpv/client.h>

#include "jni_utils.h"
#include "log.h"
#include "globals.h"
#include "node.h"

extern "C" {
    jni_func(jint, setOptionString, jstring option, jstring value);

    jni_func(jobject, getPropertyInt, jstring property);
    jni_func(jint, setPropertyInt, jstring property, jint value);
    jni_func(jobject, getPropertyDouble, jstring property);
    jni_func(jint, setPropertyDouble, jstring property, jdouble value);
    jni_func(jobject, getPropertyBoolean, jstring property);
    jni_func(jint, setPropertyBoolean, jstring property, jboolean value);
    jni_func(jstring, getPropertyString, jstring jproperty);
    jni_func(void, setPropertyString, jstring jproperty, jstring jvalue);
    jni_func(jobject, getPropertyNode, jstring jproperty);
    jni_func(void, setPropertyNode, jstring jproperty, jobject jnode);
    jni_func(jbyteArray, getPropertyByteArray, jstring jproperty);
    jni_func(jobject, getBitmapSubtitleFrame, jboolean secondary);

    jni_func(jint, observeProperty, jstring property, jint format);
}

static int get_utf8(JNIEnv *env, jstring string, std::string *value)
{
    if (!string)
        return MPV_ERROR_INVALID_PARAMETER;
    if (jstring_to_utf8(env, string, value))
        return MPV_ERROR_SUCCESS;
    return env->ExceptionCheck() ? MPV_ERROR_NOMEM : MPV_ERROR_INVALID_PARAMETER;
}

jni_func(jint, setOptionString, jstring joption, jstring jvalue) {
    std::lock_guard<std::mutex> lock(g_mpv_mutex);
    if (!check_mpv_initialized())
        return MPV_ERROR_UNINITIALIZED;

    std::string option;
    std::string value;

    int result = get_utf8(env, joption, &option);
    if (result >= 0)
        result = get_utf8(env, jvalue, &value);
    if (result >= 0)
        result = mpv_set_option_string(g_mpv, option.c_str(), value.c_str());

    return result;
}

static int common_get_property(JNIEnv *env, jstring jproperty, mpv_format format, void *output)
{
    std::lock_guard<std::mutex> lock(g_mpv_mutex);
    if (!check_mpv_initialized())
        return MPV_ERROR_UNINITIALIZED;

    std::string prop;
    int result = get_utf8(env, jproperty, &prop);
    if (result < 0)
        return result;

    result = mpv_get_property(g_mpv, prop.c_str(), format, output);
    if (result == MPV_ERROR_PROPERTY_UNAVAILABLE)
        ALOGV("mpv_get_property(%s) format %d was unavailable", prop.c_str(), format);
    else if (result < 0)
        ALOGE("mpv_get_property(%s) format %d returned error %s", prop.c_str(), format, mpv_error_string(result));

    return result;
}

static int common_set_property(JNIEnv *env, jstring jproperty, mpv_format format, void *value)
{
    std::lock_guard<std::mutex> lock(g_mpv_mutex);
    if (!check_mpv_initialized())
        return MPV_ERROR_UNINITIALIZED;

    std::string prop;
    int result = get_utf8(env, jproperty, &prop);
    if (result < 0)
        return result;

    result = mpv_set_property(g_mpv, prop.c_str(), format, value);
    if (result < 0)
        ALOGE("mpv_set_property(%s, %p) format %d returned error %s", prop.c_str(), value, format, mpv_error_string(result));

    return result;
}

static jbyteArray new_byte_array(JNIEnv *env, const struct mpv_byte_array *bytes)
{
    if (!bytes || bytes->size > static_cast<size_t>(INT32_MAX) ||
            (bytes->size > 0 && !bytes->data))
        return NULL;

    jsize size = static_cast<jsize>(bytes->size);
    jbyteArray result = env->NewByteArray(size);
    if (!result || size == 0)
        return result;

    env->SetByteArrayRegion(result, 0, size, reinterpret_cast<const jbyte *>(bytes->data));
    return result;
}

jni_func(jobject, getPropertyInt, jstring jproperty) {
    int64_t value = 0;
    if (common_get_property(env, jproperty, MPV_FORMAT_INT64, &value) < 0)
        return NULL;
    return env->NewObject(java_Integer, java_Integer_init, (jint)value);
}

jni_func(jobject, getPropertyDouble, jstring jproperty) {
    double value = 0;
    if (common_get_property(env, jproperty, MPV_FORMAT_DOUBLE, &value) < 0)
        return NULL;
    return env->NewObject(java_Double, java_Double_init, (jdouble)value);
}

jni_func(jobject, getPropertyBoolean, jstring jproperty) {
    int value = 0;
    if (common_get_property(env, jproperty, MPV_FORMAT_FLAG, &value) < 0)
        return NULL;
    return env->NewObject(java_Boolean, java_Boolean_init, (jboolean)value);
}

jni_func(jstring, getPropertyString, jstring jproperty) {
    char *value;
    if (common_get_property(env, jproperty, MPV_FORMAT_STRING, &value) < 0)
        return NULL;
    jstring jvalue = utf8_to_jstring(env, value);
    mpv_free(value);
    return jvalue;
}

jni_func(jbyteArray, getPropertyByteArray, jstring jproperty) {
    mpv_node node{};
    if (common_get_property(env, jproperty, MPV_FORMAT_NODE, &node) < 0)
        return NULL;
    jbyteArray result = node.format == MPV_FORMAT_BYTE_ARRAY ?
            new_byte_array(env, node.u.ba) : NULL;
    mpv_free_node_contents(&node);
    return result;
}

static const mpv_node *node_field(const mpv_node &node, const char *key,
                                  mpv_format format)
{
    if (node.format != MPV_FORMAT_NODE_MAP)
        return nullptr;
    for (int i = 0; i < node.u.list->num; ++i) {
        const mpv_node *value = &node.u.list->values[i];
        if (value->format == format && std::strcmp(node.u.list->keys[i], key) == 0)
            return value;
    }
    return nullptr;
}

static jobject create_subtitle_bitmap(JNIEnv *env, const mpv_node &part,
                                      jobject config, int64_t *remaining_pixels)
{
    const mpv_node *width = node_field(part, "width", MPV_FORMAT_INT64);
    const mpv_node *height = node_field(part, "height", MPV_FORMAT_INT64);
    const mpv_node *data = node_field(part, "bgra", MPV_FORMAT_BYTE_ARRAY);
    if (!width || !height || !data || width->u.int64 <= 0 ||
        height->u.int64 <= 0 || width->u.int64 > INT32_MAX ||
        height->u.int64 > INT32_MAX)
        return nullptr;
    jint w = width->u.int64;
    jint h = height->u.int64;
    int64_t pixels = int64_t(w) * h;
    if (pixels > *remaining_pixels || data->u.ba->size != size_t(pixels) * 4)
        return nullptr;
    *remaining_pixels -= pixels;

    jobject bitmap = env->CallStaticObjectMethod(
        android_graphics_Bitmap, android_graphics_Bitmap_createBitmapWH,
        w, h, config);
    if (!bitmap || env->ExceptionCheck())
        return nullptr;
    AndroidBitmapInfo info{};
    void *destination;
    if (AndroidBitmap_getInfo(env, bitmap, &info) != ANDROID_BITMAP_RESULT_SUCCESS ||
        info.format != ANDROID_BITMAP_FORMAT_RGBA_8888 ||
        AndroidBitmap_lockPixels(env, bitmap, &destination) != ANDROID_BITMAP_RESULT_SUCCESS)
        return nullptr;

    // mpv provides premultiplied BGRA; Android's bitmap storage uses premultiplied RGBA.
    const auto *source = static_cast<const uint8_t *>(data->u.ba->data);
    for (jint y = 0; y < h; ++y) {
        auto *row = static_cast<uint8_t *>(destination) + size_t(y) * info.stride;
        for (jint x = 0; x < w; ++x, source += 4, row += 4) {
            row[0] = source[2];
            row[1] = source[1];
            row[2] = source[0];
            row[3] = source[3];
        }
    }
    AndroidBitmap_unlockPixels(env, bitmap);
    return bitmap;
}

static jobject create_subtitle_frame(JNIEnv *env, const mpv_node &snapshot)
{
    const mpv_node *id = node_field(snapshot, "id", MPV_FORMAT_INT64);
    const mpv_node *track = node_field(snapshot, "track-id", MPV_FORMAT_INT64);
    const mpv_node *start = node_field(snapshot, "start", MPV_FORMAT_DOUBLE);
    const mpv_node *parts = node_field(snapshot, "parts", MPV_FORMAT_NODE_ARRAY);
    if (!id || !track || !start || !parts || parts->u.list->num <= 0)
        return nullptr;

    jclass frame = env->FindClass("is/xyz/mpv/MPVLib$BitmapSubtitleFrame");
    if (!frame)
        return nullptr;
    jmethodID constructor = env->GetMethodID(frame, "<init>",
                                              "(JID[Landroid/graphics/Bitmap;)V");
    if (!constructor)
        return nullptr;
    jobjectArray images = env->NewObjectArray(parts->u.list->num, android_graphics_Bitmap, nullptr);
    if (!images)
        return nullptr;
    jobject config = env->GetStaticObjectField(android_graphics_Bitmap_Config,
                                               android_graphics_Bitmap_Config_ARGB_8888);
    if (!config)
        return nullptr;
    int64_t remaining_pixels = 3840 * 2160;
    for (int i = 0; i < parts->u.list->num; ++i) {
        jobject image = create_subtitle_bitmap(env, parts->u.list->values[i], config,
                                               &remaining_pixels);
        if (!image)
            return nullptr;
        env->SetObjectArrayElement(images, i, image);
        env->DeleteLocalRef(image);
    }
    return env->NewObject(frame, constructor, static_cast<jlong>(id->u.int64),
                          static_cast<jint>(track->u.int64), start->u.double_, images);
}

jni_func(jobject, getBitmapSubtitleFrame, jboolean secondary) {
    const char *name = secondary ? "secondary-sub-bitmap" : "sub-bitmap";
    mpv_node snapshot{};
    {
        std::lock_guard<std::mutex> lock(g_mpv_mutex);
        if (!check_mpv_initialized() ||
            mpv_get_property(g_mpv, name, MPV_FORMAT_NODE, &snapshot) < 0)
            return nullptr;
    }
    jobject result = create_subtitle_frame(env, snapshot);
    mpv_free_node_contents(&snapshot);
    return result;
}

jni_func(jint, setPropertyInt, jstring jproperty, jint jvalue) {
    int64_t value = static_cast<int64_t>(jvalue);
    return common_set_property(env, jproperty, MPV_FORMAT_INT64, &value);
}

jni_func(jint, setPropertyDouble, jstring jproperty, jdouble jvalue) {
    double value = static_cast<double>(jvalue);
    return common_set_property(env, jproperty, MPV_FORMAT_DOUBLE, &value);
}

jni_func(jint, setPropertyBoolean, jstring jproperty, jboolean jvalue) {
    int value = jvalue == JNI_TRUE ? 1 : 0;
    return common_set_property(env, jproperty, MPV_FORMAT_FLAG, &value);
}

jni_func(void, setPropertyString, jstring jproperty, jstring jvalue) {
    std::string value;
    int result = get_utf8(env, jvalue, &value);
    const char *value_chars = value.c_str();
    if (result >= 0)
        result = common_set_property(env, jproperty, MPV_FORMAT_STRING, &value_chars);
}

jni_func(jobject, getPropertyNode, jstring jproperty) {
    mpv_node result{};
    int error = common_get_property(env, jproperty, MPV_FORMAT_NODE, &result);
    if (error < 0) return NULL;

    jobject jresult = mpv_node_to_jobject(env, &result);
    mpv_free_node_contents(&result);

    return jresult;
}

jni_func(void, setPropertyNode, jstring jproperty, jobject jnode) {
    mpv_node node{};
    int parse_error = jobject_to_mpv_node(env, jnode, &node);

    if (parse_error == 0) {
        common_set_property(env, jproperty, MPV_FORMAT_NODE, &node);
        free_mpv_node(&node);
    }
}

jni_func(jint, observeProperty, jstring property, jint format) {
    std::lock_guard<std::mutex> lock(g_mpv_mutex);
    if (!check_mpv_initialized())
        return MPV_ERROR_UNINITIALIZED;
    std::string prop;
    int result = get_utf8(env, property, &prop);
    if (result < 0)
        return result;

    result = mpv_observe_property(g_mpv, 0, prop.c_str(), (mpv_format)format);
    if (result < 0)
        ALOGE("mpv_observe_property(%s) format %d returned error %s", prop.c_str(), format, mpv_error_string(result));
    return result;
}
