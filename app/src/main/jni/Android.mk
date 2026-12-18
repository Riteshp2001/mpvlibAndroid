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
LOCAL_MODULE := libswresample
LOCAL_SRC_FILES := $(PREFIX)/lib/$(LOCAL_MODULE).so
include $(PREBUILT_SHARED_LIBRARY)

include $(CLEAR_VARS)
LOCAL_MODULE := libpostproc
LOCAL_SRC_FILES := $(PREFIX)/lib/$(LOCAL_MODULE).so
# only include if library file exists
ifneq (,$(wildcard $(LOCAL_SRC_FILES)))
include $(PREBUILT_SHARED_LIBRARY)
endif

include $(CLEAR_VARS)
LOCAL_MODULE := libavutil
LOCAL_SRC_FILES := $(PREFIX)/lib/$(LOCAL_MODULE).so
include $(PREBUILT_SHARED_LIBRARY)

include $(CLEAR_VARS)
LOCAL_MODULE := libavcodec
LOCAL_SRC_FILES := $(PREFIX)/lib/$(LOCAL_MODULE).so
include $(PREBUILT_SHARED_LIBRARY)

include $(CLEAR_VARS)
LOCAL_MODULE := libavformat
LOCAL_SRC_FILES := $(PREFIX)/lib/$(LOCAL_MODULE).so
include $(PREBUILT_SHARED_LIBRARY)

include $(CLEAR_VARS)
LOCAL_MODULE := libswscale
LOCAL_SRC_FILES := $(PREFIX)/lib/$(LOCAL_MODULE).so
include $(PREBUILT_SHARED_LIBRARY)

include $(CLEAR_VARS)
LOCAL_MODULE := libavfilter
LOCAL_SRC_FILES := $(PREFIX)/lib/$(LOCAL_MODULE).so
include $(PREBUILT_SHARED_LIBRARY)

include $(CLEAR_VARS)
LOCAL_MODULE := libavdevice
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
# AAR is what places them in the app's nativeLibraryDir at runtime.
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
	render.cpp \
	log.cpp \
	jni_utils.cpp \
	property.cpp \
	event.cpp \
	node.cpp \
	thumbnail.cpp
LOCAL_LDLIBS    := -llog -lGLESv3 -lEGL -latomic -ljnigraphics
LOCAL_SHARED_LIBRARIES := swscale avcodec avformat avutil mpv
# orender/bridges intentionally NOT listed here: libmpv dlopens liborender
# at runtime, so libplayer must not gain DT_NEEDED entries for them. The
# prebuilt modules above still install into libs/<abi> for AAR packaging.

include $(BUILD_SHARED_LIBRARY)
