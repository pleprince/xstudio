vcpkg_from_github(
    OUT_SOURCE_PATH SOURCE_PATH
    REPO AcademySoftwareFoundation/openapv
    REF "v${VERSION}"
    SHA512 09a5fea0310e4218491d34d77d4544761c4aad04cde808636ccc3b0208ec672774531a6e3db40e77dc4fea2146cb7769f25827f9fcf42fbb487b64ef27150461
    HEAD_REF main
    PATCHES
        enable-msvc.patch
        fix-pkgconfig-windows.patch
)

vcpkg_check_features(
    OUT_FEATURE_OPTIONS FEATURE_OPTIONS
    FEATURES
        tools OAPV_BUILD_APPS
)

string(COMPARE EQUAL "${VCPKG_LIBRARY_LINKAGE}" "static" OAPV_BUILD_STATIC)
string(COMPARE EQUAL "${VCPKG_LIBRARY_LINKAGE}" "dynamic" OAPV_BUILD_SHARED)

vcpkg_cmake_configure(
    SOURCE_PATH "${SOURCE_PATH}"
    OPTIONS
        ${FEATURE_OPTIONS}
        -DENABLE_TESTS=OFF
        -DOAPV_BUILD_STATIC_LIB=${OAPV_BUILD_STATIC}
        -DOAPV_BUILD_SHARED_LIB=${OAPV_BUILD_SHARED}
        -DOAPV_APP_STATIC_BUILD=${OAPV_BUILD_STATIC}
)

vcpkg_cmake_install()
vcpkg_copy_pdbs()
vcpkg_fixup_pkgconfig()

file(REMOVE_RECURSE "${CURRENT_PACKAGES_DIR}/debug/include")

file(INSTALL "${CMAKE_CURRENT_LIST_DIR}/usage" DESTINATION "${CURRENT_PACKAGES_DIR}/share/${PORT}")

if("tools" IN_LIST FEATURES)
    vcpkg_copy_tools(TOOL_NAMES oapv_app_dec oapv_app_enc AUTO_CLEAN)
endif()

vcpkg_install_copyright(FILE_LIST "${SOURCE_PATH}/LICENSE")
