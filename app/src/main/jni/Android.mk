LOCAL_PATH:= $(call my-dir)

ifeq ($(TARGET_ARCH_ABI),armeabi-v7a)
PREFIX = $(PREFIX32)
endif
ifeq ($(TARGET_ARCH_ABI),arm64-v8a)
PREFIX = $(PREFIX64)
endif
ifeq ($(TARGET_ARCH_ABI),x86_64)
PREFIX = $(PREFIX_X64)
endif
ifeq ($(TARGET_ARCH_ABI),x86)
PREFIX = $(PREFIX_X86)
endif

include $(CLEAR_VARS)
LOCAL_MODULE := libffmpeg
LOCAL_SRC_FILES := $(PREFIX)/lib/$(LOCAL_MODULE).so
LOCAL_EXPORT_C_INCLUDES := $(PREFIX)/include
include $(PREBUILT_SHARED_LIBRARY)

include $(CLEAR_VARS)
LOCAL_MODULE := libmpv
LOCAL_SRC_FILES := $(PREFIX)/lib/libmpv.so
LOCAL_EXPORT_C_INCLUDES := $(PREFIX)/include
include $(PREBUILT_SHARED_LIBRARY)

# Omniphony spatial audio: liborender + harletty decoder bridges. libmpv
# dlopens liborender at runtime (see --ad-orender-library); these prebuilts
# only exist when orender.sh ran for this ABI, and packaging them into the
# AAR is what places them in the app's nativeLibraryDir at runtime. They are
# intentionally NOT added to libplayer's LOCAL_SHARED_LIBRARIES (no
# DT_NEEDED; the prebuilt modules still install into libs/<abi>).
ifneq (,$(wildcard $(PREFIX)/lib/liborender.so))
include $(CLEAR_VARS)
LOCAL_MODULE := orender
LOCAL_SRC_FILES := $(PREFIX)/lib/liborender.so
include $(PREBUILT_SHARED_LIBRARY)
endif

ifneq (,$(wildcard $(PREFIX)/lib/libharletty_dolby_bridge.so))
include $(CLEAR_VARS)
LOCAL_MODULE := harletty_dolby_bridge
LOCAL_SRC_FILES := $(PREFIX)/lib/libharletty_dolby_bridge.so
include $(PREBUILT_SHARED_LIBRARY)
endif

ifneq (,$(wildcard $(PREFIX)/lib/libharletty_dts_bridge.so))
include $(CLEAR_VARS)
LOCAL_MODULE := harletty_dts_bridge
LOCAL_SRC_FILES := $(PREFIX)/lib/libharletty_dts_bridge.so
include $(PREBUILT_SHARED_LIBRARY)
endif

ifneq (,$(wildcard $(PREFIX)/lib/libharletty_iamf_bridge.so))
include $(CLEAR_VARS)
LOCAL_MODULE := harletty_iamf_bridge
LOCAL_SRC_FILES := $(PREFIX)/lib/libharletty_iamf_bridge.so
include $(PREBUILT_SHARED_LIBRARY)
endif

include $(CLEAR_VARS)

LOCAL_MODULE    := libplayer
LOCAL_CFLAGS    := -Werror
LOCAL_CPPFLAGS  += -std=c++11
LOCAL_SRC_FILES := \
	main.cpp \
	stream.cpp \
	render.cpp \
	request.cpp \
	log.cpp \
	jni_utils.cpp \
	property.cpp \
	event.cpp \
	audio_pcm.cpp \
	node.cpp \
	thumbnail.cpp
LOCAL_LDLIBS    := -llog -latomic -ljnigraphics -ldl
LOCAL_SHARED_LIBRARIES := ffmpeg mpv

include $(BUILD_SHARED_LIBRARY)
