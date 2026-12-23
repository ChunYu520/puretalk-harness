# the minimum version of CMake.
cmake_minimum_required(VERSION 3.4.1)
project(HarmonyDemo)

set(NATIVERENDER_ROOT_PATH ${CMAKE_CURRENT_SOURCE_DIR})

if (DEFINED PACKAGE_FIND_FILE)
    include(${PACKAGE_FIND_FILE})
endif ()

if (NOT OHOS_ARCH)
    set(OHOS_ARCH arm64-v8a)
endif ()

set(ENTRY_LIBS_DIR ${NATIVERENDER_ROOT_PATH}/../../../libs/${OHOS_ARCH})
set(KUIKLY_RENDER_SO ${NATIVERENDER_ROOT_PATH}/../../../oh_modules/@kuikly-open/render/libs/${OHOS_ARCH}/libkuikly.so)
set(SHARED_SO ${ENTRY_LIBS_DIR}/libshared.so)

include_directories(${NATIVERENDER_ROOT_PATH}
        ${NATIVERENDER_ROOT_PATH}/include)

function(import_prebuilt_shared name so_path)
    if (NOT EXISTS ${so_path})
        message(FATAL_ERROR
                "missing native library ${name}: ${so_path}\n"
                "Build the shared OHOS library before the native entry module")
    endif ()
    add_library(${name} SHARED IMPORTED)
    set_target_properties(${name}
            PROPERTIES
            IMPORTED_LOCATION ${so_path})
endfunction()

import_prebuilt_shared(kuikly_render ${KUIKLY_RENDER_SO})
import_prebuilt_shared(kuikly_shared ${SHARED_SO})

add_library(entry SHARED napi_init.cpp local_dsh.cpp)
target_link_directories(entry PUBLIC ${ENTRY_LIBS_DIR})
target_link_options(entry PRIVATE "-Wl,--no-undefined")
target_link_libraries(entry PUBLIC
        libace_napi.z.so
        libhilog_ndk.z.so
        dl
        kuikly_shared
        kuikly_render)

set(PURETALK_NODE_LIB ${ENTRY_LIBS_DIR}/libnode.so)
set(PURETALK_NODE_HEADERS ${CMAKE_CURRENT_SOURCE_DIR}/local-node-headers)
if (EXISTS ${PURETALK_NODE_LIB} AND EXISTS ${PURETALK_NODE_HEADERS}/node_api.h)
    import_prebuilt_shared(puretalk_node ${PURETALK_NODE_LIB})
    add_library(system SHARED vendor/dsh-flock/flock.c)
    target_include_directories(system PRIVATE ${PURETALK_NODE_HEADERS})
    target_compile_definitions(system PRIVATE NAPI_VERSION=8)
    target_link_libraries(system PRIVATE puretalk_node)
endif ()
