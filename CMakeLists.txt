cmake_minimum_required(VERSION 3.21)
project(OwlSwitch VERSION 1.8.1 LANGUAGES CXX)

if(NOT APPLE)
    message(FATAL_ERROR "This fork is macOS-only. Configure and build it on macOS.")
endif()

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
# Keep generated moc includes relative to declared include directories. Besides
# making moc output reproducible, this avoids broken paths when the build tree
# is reached through a symlink such as macOS's /tmp -> /private/tmp.
set(CMAKE_AUTOMOC_PATH_PREFIX ON)
set(APP_PRODUCT_NAME "OwlSwitch")
set(APP_DISPLAY_NAME "${APP_PRODUCT_NAME}")
# Retained only so installations older than 1.6.4 can discover and validate
# future OwlSwitch updates. This is not used for current project or artifact naming.
set(APP_LEGACY_NAME "240-mp-jellyfin")
set(APP_RELEASE_TAG "v1.8.1")
# The 1.6.4 updater requires this signed identity. Changing it requires a
# separately released transition version whose updater trusts both identities.
set(APP_BUNDLE_IDENTIFIER "com.240mp.jellyfin" CACHE STRING "macOS bundle identifier")
set(APP_UPDATE_REPOSITORY "aindaco1/owl-switch" CACHE STRING "GitHub update repository")
set(APP_UPDATE_TEAM_ID "PWT3Q52LZ2" CACHE STRING "Expected Developer ID team for updates")

include(GNUInstallDirs)
include(CTest)
if(BUILD_TESTING)
    add_test(NAME macos_release_signatures COMMAND /bin/bash
        "${CMAKE_SOURCE_DIR}/tests/MacosSigningTest.sh"
        "${CMAKE_SOURCE_DIR}/scripts/verify_macos_signatures.sh")
endif()

find_package(Qt6 REQUIRED COMPONENTS Core Gui Quick Qml Network Svg)
find_package(OpenSSL REQUIRED)
find_program(MPV_EXECUTABLE NAMES mpv)
find_program(FFMPEG_EXECUTABLE NAMES ffmpeg)
find_program(FFPROBE_EXECUTABLE NAMES ffprobe)
include(cmake/BundledHelpers.cmake)
file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/generated")
configure_file(
    "${CMAKE_SOURCE_DIR}/cmake/helper-manifest.json.in"
    "${CMAKE_BINARY_DIR}/generated/helper-manifest.json"
    @ONLY)

if(MPV_EXECUTABLE)
    get_filename_component(MPV_EXECUTABLE_REAL "${MPV_EXECUTABLE}" REALPATH)
    message(STATUS "mpv found and will be bundled for packaged macOS apps: ${MPV_EXECUTABLE_REAL}")
    # Vulkan discovers MoltenVK through a JSON manifest rather than an otool
    # dependency. Package it explicitly so clean Macs use the same GPU backend.
    find_library(MOLTENVK_LIBRARY NAMES MoltenVK REQUIRED
        PATHS /opt/homebrew/opt/molten-vk/lib /usr/local/opt/molten-vk/lib)
    get_filename_component(MOLTENVK_LIBRARY_REAL "${MOLTENVK_LIBRARY}" REALPATH)
    get_filename_component(MOLTENVK_LIBRARY_DIR "${MOLTENVK_LIBRARY_REAL}" DIRECTORY)
    get_filename_component(MOLTENVK_ROOT "${MOLTENVK_LIBRARY_DIR}" DIRECTORY)
    set(MOLTENVK_LICENSE "${MOLTENVK_ROOT}/LICENSE")
    if(NOT EXISTS "${MOLTENVK_LICENSE}")
        message(FATAL_ERROR "MoltenVK's distribution license is missing")
    endif()
    file(READ "${MOLTENVK_ROOT}/etc/vulkan/icd.d/MoltenVK_icd.json" MOLTENVK_ICD)
    string(JSON MOLTENVK_ICD SET "${MOLTENVK_ICD}" ICD library_path
        "\"../../../Frameworks/libMoltenVK.dylib\"")
    file(WRITE "${CMAKE_BINARY_DIR}/generated/MoltenVK_icd.json" "${MOLTENVK_ICD}\n")
else()
    message(WARNING "mpv was not found. Packaged apps will still build, but playback will require mpv on PATH.")
endif()

if(FFPROBE_EXECUTABLE)
    get_filename_component(FFPROBE_EXECUTABLE_REAL "${FFPROBE_EXECUTABLE}" REALPATH)
    message(STATUS "ffprobe found and will be bundled for packaged macOS apps: ${FFPROBE_EXECUTABLE_REAL}")
else()
    message(WARNING "ffprobe was not found. Packaged apps will still run, but local track probing will require ffprobe on PATH.")
endif()

if(FFMPEG_EXECUTABLE)
    get_filename_component(FFMPEG_EXECUTABLE_REAL "${FFMPEG_EXECUTABLE}" REALPATH)
    message(STATUS "ffmpeg found and will be bundled for Karaoke prefetch: ${FFMPEG_EXECUTABLE_REAL}")
else()
    message(WARNING "ffmpeg was not found. Karaoke will play normally, but high-quality background prefetch will be unavailable.")
endif()

enable_language(OBJCXX)
add_subdirectory(shared/dust-wave-platform/qt)

set(NATURE_AUDIO_SOURCES
    src/modules/nature/NatureSoundtrack.cpp
    src/player/AudioCrossfadePlayer.cpp
)

add_executable(owlswitch
    src/main.cpp
    src/AppDataMigration.cpp
    src/AppCore.cpp
    src/display/DisplaySelection.cpp
    src/modules/local_files/LocalFilesBackend.cpp
    src/modules/plex/PlexBackend.cpp
    src/modules/jellyfin/JellyfinBackend.cpp
    src/modules/karaoke/KaraokeBackend.cpp
    src/modules/tumblr_screensaver/TumblrScreensaverBackend.cpp
    src/modules/nature/NatureBackend.cpp
    ${NATURE_AUDIO_SOURCES}
    src/player/MpvController.cpp
    src/input/IdleTracker.cpp
    src/input/InputManager.mm
    src/update/UpdateManager.cpp
    src/tools/HelperResolver.cpp
    src/tools/TlsTrust.cpp
    src/tools/YouTubeJob.cpp
    src/tools/YouTubePolicy.cpp
    src/diagnostics/DiagnosticsManager.cpp
    src/macos_utils.mm
)

add_library(app_build_config INTERFACE)
set_source_files_properties("${BUNDLED_TLS_CA}" PROPERTIES QT_RESOURCE_ALIAS "cacert.pem")
qt_add_resources(owlswitch tls_trust
    PREFIX "/security"
    FILES "${BUNDLED_TLS_CA}"
)
target_compile_definitions(app_build_config INTERFACE
    APP_VERSION="${PROJECT_VERSION}"
    APP_BUNDLE_IDENTIFIER="${APP_BUNDLE_IDENTIFIER}"
    APP_UPDATE_REPOSITORY="${APP_UPDATE_REPOSITORY}"
    APP_UPDATE_TEAM_ID="${APP_UPDATE_TEAM_ID}"
    APP_PRODUCT_NAME="${APP_PRODUCT_NAME}"
    APP_BUNDLE_NAME="${APP_DISPLAY_NAME}.app"
    APP_LEGACY_BUNDLE_NAME="${APP_LEGACY_NAME}.app"
)

target_compile_definitions(owlswitch PRIVATE
    DEV_YT_DLP_EXECUTABLE="${YT_DLP_EXECUTABLE}"
    DEV_DENO_EXECUTABLE="${DENO_EXECUTABLE}"
    BUNDLED_YT_DLP_VERSION="${YT_DLP_VERSION}"
)

target_link_libraries(owlswitch PRIVATE
    app_build_config
    DustWaveQtSupport
    DustWaveQtUpdates
    Qt6::Core
    Qt6::Gui
    Qt6::Quick
    Qt6::Qml
    Qt6::Network
    Qt6::Svg
    OpenSSL::Crypto
    "-framework AppKit"
    "-framework CoreFoundation"
    "-framework IOKit"
    "-framework GameController"
)

target_include_directories(owlswitch PRIVATE
    src
)

if(BUILD_TESTING)
    find_package(Qt6 REQUIRED COMPONENTS Test)
    find_program(QML_TEST_RUNNER qmltestrunner REQUIRED)
    add_test(NAME media_navigation_qml COMMAND "${QML_TEST_RUNNER}"
        -input "${CMAKE_SOURCE_DIR}/tests/qml" -import "${CMAKE_SOURCE_DIR}/views"
        -platform offscreen)

    add_executable(tls_trust_tests tests/TlsTrustTest.cpp src/tools/TlsTrust.cpp)
    target_include_directories(tls_trust_tests PRIVATE src)
    target_compile_definitions(tls_trust_tests PRIVATE TEST_TLS_CA="${BUNDLED_TLS_CA}")
    target_link_libraries(tls_trust_tests PRIVATE Qt6::Core Qt6::Network Qt6::Test)
    add_test(NAME tls_trust COMMAND tls_trust_tests)

    add_executable(app_core_tests
        tests/AppCoreTest.cpp
        src/AppCore.cpp
    )
    target_compile_definitions(app_core_tests PRIVATE
        TEST_SOURCE_ROOT="${CMAKE_SOURCE_DIR}"
    )
    target_include_directories(app_core_tests PRIVATE src)
    target_link_libraries(app_core_tests PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Network Qt6::Test)
    add_test(NAME app_core COMMAND app_core_tests)

    add_executable(app_data_migration_tests
        tests/AppDataMigrationTest.cpp
        src/AppDataMigration.cpp
    )
    target_include_directories(app_data_migration_tests PRIVATE src)
    target_link_libraries(app_data_migration_tests PRIVATE Qt6::Core Qt6::Test)
    add_test(NAME app_data_migration COMMAND app_data_migration_tests)

    add_executable(display_selection_tests
        tests/DisplaySelectionTest.cpp
        src/display/DisplaySelection.cpp
    )
    target_include_directories(display_selection_tests PRIVATE src)
    target_link_libraries(display_selection_tests PRIVATE Qt6::Core Qt6::Test)
    add_test(NAME display_selection COMMAND display_selection_tests)

    add_executable(right_shift_back_tracker_tests
        tests/RightShiftBackTrackerTest.cpp
    )
    target_include_directories(right_shift_back_tracker_tests PRIVATE src)
    target_link_libraries(right_shift_back_tracker_tests PRIVATE Qt6::Core Qt6::Test)
    add_test(NAME right_shift_back_tracker COMMAND right_shift_back_tracker_tests)

    add_executable(input_manager_tests
        tests/InputManagerTest.mm
        src/AppCore.cpp
        src/input/InputManager.mm
    )
    target_include_directories(input_manager_tests PRIVATE src)
    target_link_libraries(input_manager_tests PRIVATE
        Qt6::Core Qt6::Gui Qt6::Quick Qt6::Qml Qt6::Network Qt6::Test
        "-framework GameController"
    )
    add_test(NAME input_manager COMMAND input_manager_tests)

    add_executable(remap_controls_qml_tests
        tests/RemapControlsQmlTest.mm
        src/AppCore.cpp
        src/input/InputManager.mm
    )
    target_compile_definitions(remap_controls_qml_tests PRIVATE
        TEST_SOURCE_ROOT="${CMAKE_SOURCE_DIR}"
    )
    target_include_directories(remap_controls_qml_tests PRIVATE src)
    target_link_libraries(remap_controls_qml_tests PRIVATE
        Qt6::Core Qt6::Gui Qt6::Quick Qt6::Qml Qt6::Network Qt6::Test
        "-framework GameController"
    )
    add_test(NAME remap_controls_qml COMMAND remap_controls_qml_tests)

    add_executable(karaoke_backend_tests
        tests/KaraokeBackendTest.cpp
        src/modules/karaoke/KaraokeBackend.cpp
        src/tools/HelperResolver.cpp
        src/tools/YouTubeJob.cpp
        src/tools/YouTubePolicy.cpp
    )
    target_compile_definitions(karaoke_backend_tests PRIVATE
        DEV_YT_DLP_EXECUTABLE="${YT_DLP_EXECUTABLE}"
        DEV_DENO_EXECUTABLE="${DENO_EXECUTABLE}"
        BUNDLED_YT_DLP_VERSION="${YT_DLP_VERSION}"
    )
    target_include_directories(karaoke_backend_tests PRIVATE src)
    target_link_libraries(karaoke_backend_tests PRIVATE Qt6::Core Qt6::Test)
    add_test(NAME karaoke_backend COMMAND karaoke_backend_tests)

    add_executable(playback_selector_qml_tests
        tests/PlaybackSelectorQmlTest.cpp
    )
    target_compile_definitions(playback_selector_qml_tests PRIVATE
        TEST_SOURCE_ROOT="${CMAKE_SOURCE_DIR}"
    )
    target_link_libraries(playback_selector_qml_tests PRIVATE Qt6::Core Qt6::Gui Qt6::Quick Qt6::Qml Qt6::Test)
    add_test(NAME playback_selector_qml COMMAND playback_selector_qml_tests)

    add_executable(media_output_lease_tests
        tests/MediaOutputLeaseTest.cpp
    )
    target_compile_definitions(media_output_lease_tests PRIVATE
        TEST_SOURCE_ROOT="${CMAKE_SOURCE_DIR}"
    )
    target_link_libraries(media_output_lease_tests PRIVATE Qt6::Core Qt6::Qml Qt6::Test)
    add_test(NAME media_output_lease COMMAND media_output_lease_tests)

    add_executable(track_preview_policy_tests
        tests/TrackPreviewPolicyTest.cpp
    )
    target_compile_definitions(track_preview_policy_tests PRIVATE
        TEST_SOURCE_ROOT="${CMAKE_SOURCE_DIR}"
    )
    target_link_libraries(track_preview_policy_tests PRIVATE Qt6::Core Qt6::Qml Qt6::Test)
    add_test(NAME track_preview_policy COMMAND track_preview_policy_tests)

    add_executable(playback_request_tests tests/PlaybackRequestTest.cpp)
    target_include_directories(playback_request_tests PRIVATE src)
    target_link_libraries(playback_request_tests PRIVATE Qt6::Core Qt6::Test)
    add_test(NAME playback_request COMMAND playback_request_tests)

    add_executable(mpv_controller_tests
        tests/MpvControllerTest.cpp
        src/player/MpvController.cpp
        src/tools/HelperResolver.cpp
        src/tools/YouTubePolicy.cpp
        src/AppCore.cpp
    )
    target_include_directories(mpv_controller_tests PRIVATE src)
    target_compile_definitions(mpv_controller_tests PRIVATE OWL_SIRI_PREVIEW)
    target_link_libraries(mpv_controller_tests PRIVATE
        Qt6::Core Qt6::Gui Qt6::Qml Qt6::Network Qt6::Test
    )
    add_test(NAME mpv_controller COMMAND mpv_controller_tests)

    add_executable(retro_tv_data_tests
        tests/RetroTvDataTest.cpp
    )
    target_compile_definitions(retro_tv_data_tests PRIVATE
        TEST_SOURCE_ROOT="${CMAKE_SOURCE_DIR}"
    )
    target_link_libraries(retro_tv_data_tests PRIVATE Qt6::Core Qt6::Qml Qt6::Test)
    add_test(NAME retro_tv_data COMMAND retro_tv_data_tests)

    add_executable(local_files_backend_tests
        tests/LocalFilesBackendTest.cpp
        src/modules/local_files/LocalFilesBackend.cpp
        src/tools/HelperResolver.cpp
        src/tools/YouTubeJob.cpp
        src/tools/YouTubePolicy.cpp
    )
    target_compile_definitions(local_files_backend_tests PRIVATE
        DEV_YT_DLP_EXECUTABLE="${YT_DLP_EXECUTABLE}"
        DEV_DENO_EXECUTABLE="${DENO_EXECUTABLE}"
    )
    target_include_directories(local_files_backend_tests PRIVATE src)
    target_link_libraries(local_files_backend_tests PRIVATE Qt6::Core Qt6::Network Qt6::Test)
    add_test(NAME local_files_backend COMMAND local_files_backend_tests)

    add_executable(youtube_tools_tests
        tests/YouTubeToolsTest.cpp
        src/tools/HelperResolver.cpp
        src/tools/YouTubeJob.cpp
        src/tools/YouTubePolicy.cpp
    )
    target_include_directories(youtube_tools_tests PRIVATE src)
    target_link_libraries(youtube_tools_tests PRIVATE Qt6::Core Qt6::Test)
    add_test(NAME youtube_tools COMMAND youtube_tools_tests)

    add_executable(diagnostics_manager_tests
        tests/DiagnosticsManagerTest.cpp
        src/diagnostics/DiagnosticsManager.cpp
    )
    target_include_directories(diagnostics_manager_tests PRIVATE src)
    target_link_libraries(diagnostics_manager_tests PRIVATE
        app_build_config DustWaveQtSupport Qt6::Core Qt6::Network Qt6::Test)
    add_test(NAME diagnostics_manager COMMAND diagnostics_manager_tests)

    add_executable(update_manager_tests
        tests/UpdateManagerTest.cpp
        src/update/UpdateManager.cpp
    )
    target_include_directories(update_manager_tests PRIVATE src)
    target_link_libraries(update_manager_tests PRIVATE app_build_config DustWaveQtUpdates Qt6::Core Qt6::Gui Qt6::Network Qt6::Test)
    add_test(NAME update_manager COMMAND update_manager_tests)

    add_executable(jellyfin_backend_tests
        tests/JellyfinBackendTest.cpp
        src/modules/jellyfin/JellyfinBackend.cpp
    )
    target_include_directories(jellyfin_backend_tests PRIVATE src)
    target_link_libraries(jellyfin_backend_tests PRIVATE Qt6::Core Qt6::Network Qt6::Test)
    add_test(NAME jellyfin_backend COMMAND jellyfin_backend_tests)

    add_executable(jellyfin_media_tests
        tests/JellyfinMediaTest.cpp
    )
    target_compile_definitions(jellyfin_media_tests PRIVATE
        TEST_SOURCE_ROOT="${CMAKE_SOURCE_DIR}"
    )
    target_link_libraries(jellyfin_media_tests PRIVATE Qt6::Core Qt6::Qml Qt6::Test)
    add_test(NAME jellyfin_media COMMAND jellyfin_media_tests)

    add_executable(tumblr_screensaver_backend_tests
        tests/TumblrScreensaverBackendTest.cpp
        src/modules/tumblr_screensaver/TumblrScreensaverBackend.cpp
    )
    target_include_directories(tumblr_screensaver_backend_tests PRIVATE src)
    target_link_libraries(tumblr_screensaver_backend_tests PRIVATE Qt6::Core Qt6::Network Qt6::Test)
    add_test(NAME tumblr_screensaver_backend COMMAND tumblr_screensaver_backend_tests)

    add_executable(tumblr_media_qml_tests
        tests/TumblrMediaQmlTest.cpp
    )
    target_compile_definitions(tumblr_media_qml_tests PRIVATE
        TEST_SOURCE_ROOT="${CMAKE_SOURCE_DIR}"
    )
    target_link_libraries(tumblr_media_qml_tests PRIVATE Qt6::Core Qt6::Gui Qt6::Quick Qt6::Qml Qt6::Test)
    add_test(NAME tumblr_media_qml COMMAND tumblr_media_qml_tests)

    add_executable(nature_player_qml_tests tests/NaturePlayerQmlTest.cpp)
    target_compile_definitions(nature_player_qml_tests PRIVATE TEST_SOURCE_ROOT="${CMAKE_SOURCE_DIR}")
    target_link_libraries(nature_player_qml_tests PRIVATE Qt6::Core Qt6::Gui Qt6::Quick Qt6::Qml Qt6::Test)
    add_test(NAME nature_player_qml COMMAND nature_player_qml_tests)

    add_executable(nature_backend_tests
        tests/NatureBackendTest.cpp
        src/modules/nature/NatureBackend.cpp
        ${NATURE_AUDIO_SOURCES}
        src/player/MpvController.cpp
        src/tools/HelperResolver.cpp
        src/tools/YouTubePolicy.cpp
        src/AppCore.cpp
    )
    target_include_directories(nature_backend_tests PRIVATE src)
    target_link_libraries(nature_backend_tests PRIVATE
        Qt6::Core Qt6::Gui Qt6::Qml Qt6::Network Qt6::Test "-framework CoreFoundation"
    )
    add_test(NAME nature_backend COMMAND nature_backend_tests)

    foreach(audio_suite IN ITEMS NatureSoundtrack AudioCrossfadePlayer)
        string(TOLOWER "${audio_suite}" audio_target)
        add_executable(${audio_target}_tests
            tests/${audio_suite}Test.cpp
            ${NATURE_AUDIO_SOURCES}
            src/player/MpvController.cpp
            src/tools/HelperResolver.cpp
            src/tools/YouTubePolicy.cpp
            src/AppCore.cpp
        )
        target_include_directories(${audio_target}_tests PRIVATE src)
        target_compile_definitions(${audio_target}_tests PRIVATE TEST_SOURCE_ROOT="${CMAKE_SOURCE_DIR}")
        target_link_libraries(${audio_target}_tests PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Network Qt6::Test)
        add_test(NAME ${audio_target} COMMAND ${audio_target}_tests)
    endforeach()

    add_test(
        NAME macos_dmg_contract
        COMMAND /bin/zsh
            "${CMAKE_SOURCE_DIR}/tests/MacosDmgContractTest.zsh"
            "${CMAKE_SOURCE_DIR}/scripts/macos_dmg_contract.zsh"
    )

    add_test(
        NAME macos_qt_dependency_contract
        COMMAND /bin/zsh
            "${CMAKE_SOURCE_DIR}/tests/MacosQtDependencyContractTest.zsh"
            "${CMAKE_SOURCE_DIR}/scripts/macos_verify_no_qtquickcontrols.zsh"
    )

    add_test(
        NAME release_metadata
        COMMAND "${CMAKE_COMMAND}"
            "-DSOURCE_ROOT=${CMAKE_SOURCE_DIR}"
            "-DRELEASE_VERSION=${PROJECT_VERSION}"
            "-DRELEASE_TAG=${APP_RELEASE_TAG}"
            -P "${CMAKE_SOURCE_DIR}/tests/ReleaseMetadataTest.cmake"
    )

    add_test(
        NAME macos_toolchain
        COMMAND /usr/bin/python3 -B "${CMAKE_SOURCE_DIR}/tests/MacosToolchainTest.py"
    )

    add_test(
        NAME macos_framework_links
        COMMAND /usr/bin/python3 "${CMAKE_SOURCE_DIR}/tests/MacosFrameworkLinksTest.py"
    )

    add_test(
        NAME ci_app_artifact
        COMMAND /usr/bin/python3
            "${CMAKE_SOURCE_DIR}/tests/CiAppArtifactTest.py"
            "${CMAKE_SOURCE_DIR}/scripts/ci_app_artifact.py"
    )

    add_test(
        NAME native_window_observation
        COMMAND /usr/bin/python3
            "${CMAKE_SOURCE_DIR}/tests/native_display/test_regression.py"
    )

    add_test(
        NAME release_ci_reuse
        COMMAND /bin/zsh
            "${CMAKE_SOURCE_DIR}/tests/ReleaseCiReuseTest.zsh"
            "${CMAKE_SOURCE_DIR}"
    )

    add_test(
        NAME bundled_helper_verification
        COMMAND /bin/zsh
            "${CMAKE_SOURCE_DIR}/tests/BundledHelpersVerificationTest.zsh"
            "${CMAKE_SOURCE_DIR}/scripts/macos_verify_bundled_helpers.sh"
    )
endif()

# ── macOS bundle metadata ──────────────────────────────────────────────────────
set_target_properties(owlswitch PROPERTIES
    OUTPUT_NAME "${APP_DISPLAY_NAME}"
    MACOSX_BUNDLE TRUE
    MACOSX_BUNDLE_INFO_PLIST "${CMAKE_SOURCE_DIR}/cmake/OwlSwitchInfo.plist.in"
    MACOSX_BUNDLE_BUNDLE_NAME "${APP_PRODUCT_NAME}"
    MACOSX_BUNDLE_BUNDLE_VERSION "${PROJECT_VERSION}"
    MACOSX_BUNDLE_SHORT_VERSION_STRING "${PROJECT_VERSION}"
    MACOSX_BUNDLE_GUI_IDENTIFIER "${APP_BUNDLE_IDENTIFIER}"
    MACOSX_BUNDLE_ICON_FILE "assets/images/owl-switch"
    INSTALL_RPATH_USE_LINK_PATH TRUE
)
dustwave_embed_sparkle(owlswitch)

# Keep a compatibility executable alias inside the renamed bundle. Released
# 1.6.3 updaters validate this historical path before copying the new app.
add_custom_command(TARGET owlswitch POST_BUILD
    COMMAND ${CMAKE_COMMAND} -E remove -f
        "$<TARGET_BUNDLE_CONTENT_DIR:owlswitch>/MacOS/${APP_LEGACY_NAME}"
    COMMAND ${CMAKE_COMMAND} -E create_symlink
        "${APP_DISPLAY_NAME}"
        "$<TARGET_BUNDLE_CONTENT_DIR:owlswitch>/MacOS/${APP_LEGACY_NAME}"
    COMMENT "Adding legacy executable alias for updater compatibility"
)

# Only the isolated Debug build links the optional App Intents object.
if(OWL_SIRI_STAGE)
    if(NOT CMAKE_OSX_ARCHITECTURES STREQUAL "arm64" OR NOT CMAKE_BUILD_TYPE STREQUAL "Debug"
       OR NOT DEFINED ENV{CI} OR NOT CMAKE_OSX_DEPLOYMENT_TARGET STREQUAL "26.0")
        message(FATAL_ERROR "Use the isolated arm64 macOS 26 Debug preview build")
    endif()
    if(NOT EXISTS "${OWL_SIRI_STAGE}/Intents.o" OR NOT EXISTS "${OWL_SIRI_STAGE}/Metadata.appintents/extract.actionsdata")
        message(FATAL_ERROR "Missing Siri preview object or metadata")
    endif()
    execute_process(COMMAND xcrun --find swiftc OUTPUT_VARIABLE swiftc OUTPUT_STRIP_TRAILING_WHITESPACE COMMAND_ERROR_IS_FATAL ANY)
    get_filename_component(swift_bin "${swiftc}" DIRECTORY)
    target_compile_definitions(owlswitch PRIVATE OWL_SIRI_PREVIEW)
    target_link_directories(owlswitch PRIVATE "${swift_bin}/../lib/swift/macosx" /usr/lib/swift)
    target_sources(owlswitch PRIVATE "${OWL_SIRI_STAGE}/Intents.o")
    add_custom_command(TARGET owlswitch POST_BUILD
        COMMAND ${CMAKE_COMMAND} -E copy_directory "${OWL_SIRI_STAGE}/Metadata.appintents"
            "$<TARGET_BUNDLE_CONTENT_DIR:owlswitch>/Resources/Metadata.appintents")
endif()

# ── Dev bundle symlink (macOS only, non-CI) ───────────────────────────────────
# Makes double-clicking the app bundle work during development by symlinking
# Contents/Resources → repo root so resolveAppRoot() finds the QML files.
# Skipped in CI (ENV{CI} is set by GitHub Actions) because cmake --install
# populates Resources with real files — a symlink in the build tree would be
# packaged into the DMG pointing to a CI path that doesn't exist on end-user Macs.
if(APPLE AND NOT DEFINED ENV{CI})
    add_custom_command(TARGET owlswitch POST_BUILD
        COMMAND ${CMAKE_COMMAND} -E remove -f
            "$<TARGET_BUNDLE_CONTENT_DIR:owlswitch>/Resources"
        COMMAND ${CMAKE_COMMAND} -E create_symlink
            "${CMAKE_SOURCE_DIR}"
            "$<TARGET_BUNDLE_CONTENT_DIR:owlswitch>/Resources"
        COMMENT "Symlinking repo root as bundle Resources (dev build)"
    )
endif()

# ── Install rules ──────────────────────────────────────────────────────────────
install(TARGETS owlswitch BUNDLE DESTINATION . COMPONENT Runtime)

install(CODE "
    set(legacy_executable \"\$ENV{DESTDIR}\${CMAKE_INSTALL_PREFIX}/${APP_DISPLAY_NAME}.app/Contents/MacOS/${APP_LEGACY_NAME}\")
    file(REMOVE \"\${legacy_executable}\")
    execute_process(
        COMMAND \"${CMAKE_COMMAND}\" -E create_symlink
            \"${APP_DISPLAY_NAME}\" \"\${legacy_executable}\"
        RESULT_VARIABLE legacy_executable_result
    )
    if(NOT legacy_executable_result EQUAL 0)
        message(FATAL_ERROR \"Failed to add legacy executable alias\")
    endif()
")

# Dev builds symlink Contents/Resources to the repo root. If a local
# cmake --install copies that symlink, subsequent install rules write back
# into the source tree. Replace it with a real Resources directory in the
# install image before copying app resources and helper tools.
install(CODE "
    set(installed_resources \"\$ENV{DESTDIR}\${CMAKE_INSTALL_PREFIX}/${APP_DISPLAY_NAME}.app/Contents/Resources\")
    execute_process(COMMAND /bin/rm -rf \"\${installed_resources}\")
    file(MAKE_DIRECTORY \"\${installed_resources}\")
")

# Use a hardcoded relative path — $<TARGET_BUNDLE_CONTENT_DIR> resolves to
# the build tree, not the install prefix, inside install() rules.
if(OWL_SIRI_STAGE)
    install(DIRECTORY "${OWL_SIRI_STAGE}/Metadata.appintents"
        DESTINATION "${APP_DISPLAY_NAME}.app/Contents/Resources" COMPONENT Runtime)
endif()

install(FILES "${CMAKE_SOURCE_DIR}/Main.qml"
    DESTINATION "${APP_DISPLAY_NAME}.app/Contents/Resources"
    COMPONENT Runtime)

install(DIRECTORY
    "${CMAKE_SOURCE_DIR}/views"
    "${CMAKE_SOURCE_DIR}/modules"
    "${CMAKE_SOURCE_DIR}/assets"
    DESTINATION "${APP_DISPLAY_NAME}.app/Contents/Resources"
    COMPONENT Runtime
    PATTERN ".DS_Store" EXCLUDE
    PATTERN "*.iconset" EXCLUDE)

install(FILES
    "${CMAKE_SOURCE_DIR}/scripts/media-keys.lua"
    "${CMAKE_SOURCE_DIR}/scripts/mpv-osc.lua"
    "${CMAKE_SOURCE_DIR}/scripts/screensaver.lua"
    DESTINATION "${APP_DISPLAY_NAME}.app/Contents/Resources/scripts"
    COMPONENT Runtime)

install(PROGRAMS "${YT_DLP_EXECUTABLE}"
    DESTINATION "${APP_DISPLAY_NAME}.app/Contents/Resources/bin"
    RENAME yt-dlp
    COMPONENT Runtime)

if(YT_DLP_RUNTIME_DIRECTORY)
    install(DIRECTORY "${YT_DLP_RUNTIME_DIRECTORY}"
        DESTINATION "${APP_DISPLAY_NAME}.app/Contents/Resources/bin"
        USE_SOURCE_PERMISSIONS
        COMPONENT Runtime)
    install(FILES "${BUNDLED_TLS_CA}"
        DESTINATION "${APP_DISPLAY_NAME}.app/Contents/Resources/bin/_internal/certifi"
        RENAME cacert.pem COMPONENT Runtime)
endif()

install(PROGRAMS "${DENO_EXECUTABLE}"
    DESTINATION "${APP_DISPLAY_NAME}.app/Contents/Resources/bin"
    RENAME deno
    COMPONENT Runtime)

install(FILES
    "${CMAKE_SOURCE_DIR}/LICENSE"
    ${BUNDLED_YT_DLP_LICENSES}
    "${BUNDLED_DENO_LICENSE}"
    DESTINATION "${APP_DISPLAY_NAME}.app/Contents/Resources/licenses"
    COMPONENT Runtime)

install(FILES "${DUSTWAVE_SPARKLE_LICENSE}"
    DESTINATION "${APP_DISPLAY_NAME}.app/Contents/Resources/licenses"
    RENAME LICENSE.Sparkle COMPONENT Runtime)
install(FILES "${CMAKE_SOURCE_DIR}/shared/dust-wave-platform/LICENSE"
    DESTINATION "${APP_DISPLAY_NAME}.app/Contents/Resources/licenses"
    RENAME LICENSE.DustWavePlatform COMPONENT Runtime)

install(FILES "${CMAKE_BINARY_DIR}/generated/helper-manifest.json"
    DESTINATION "${APP_DISPLAY_NAME}.app/Contents/Resources"
    COMPONENT Runtime)

if(MPV_EXECUTABLE)
    install(CODE "
        execute_process(
            COMMAND /bin/zsh
                \"${CMAKE_SOURCE_DIR}/scripts/macos_bundle_tool_deps.zsh\"
                \"\$ENV{DESTDIR}\${CMAKE_INSTALL_PREFIX}/${APP_DISPLAY_NAME}.app\"
                \"${MPV_EXECUTABLE_REAL}\"
                \"Contents/Resources/bin\"
            RESULT_VARIABLE bundle_mpv_result
        )
        if(NOT bundle_mpv_result EQUAL 0)
            message(FATAL_ERROR \"Failed to bundle mpv into ${APP_DISPLAY_NAME}.app\")
        endif()
        execute_process(
            COMMAND /bin/zsh
                \"${CMAKE_SOURCE_DIR}/scripts/macos_bundle_tool_deps.zsh\"
                \"\$ENV{DESTDIR}\${CMAKE_INSTALL_PREFIX}/${APP_DISPLAY_NAME}.app\"
                \"${MOLTENVK_LIBRARY_REAL}\"
                \"Contents/Frameworks\"
            RESULT_VARIABLE bundle_moltenvk_result
        )
        if(NOT bundle_moltenvk_result EQUAL 0)
            message(FATAL_ERROR \"Failed to bundle MoltenVK into ${APP_DISPLAY_NAME}.app\")
        endif()
    ")
    install(FILES "${CMAKE_BINARY_DIR}/generated/MoltenVK_icd.json"
        DESTINATION "${APP_DISPLAY_NAME}.app/Contents/Resources/vulkan/icd.d"
        COMPONENT Runtime)
    install(FILES "${MOLTENVK_LICENSE}"
        DESTINATION "${APP_DISPLAY_NAME}.app/Contents/Resources/licenses"
        RENAME LICENSE.MoltenVK COMPONENT Runtime)
endif()

if(FFPROBE_EXECUTABLE)
    install(CODE "
        execute_process(
            COMMAND /bin/zsh
                \"${CMAKE_SOURCE_DIR}/scripts/macos_bundle_tool_deps.zsh\"
                \"\$ENV{DESTDIR}\${CMAKE_INSTALL_PREFIX}/${APP_DISPLAY_NAME}.app\"
                \"${FFPROBE_EXECUTABLE_REAL}\"
                \"Contents/Resources/bin\"
            RESULT_VARIABLE bundle_ffprobe_result
        )
        if(NOT bundle_ffprobe_result EQUAL 0)
            message(FATAL_ERROR \"Failed to bundle ffprobe into ${APP_DISPLAY_NAME}.app\")
        endif()
    ")
endif()

if(FFMPEG_EXECUTABLE)
    install(CODE "
        execute_process(
            COMMAND /bin/zsh
                \"${CMAKE_SOURCE_DIR}/scripts/macos_bundle_tool_deps.zsh\"
                \"\$ENV{DESTDIR}\${CMAKE_INSTALL_PREFIX}/${APP_DISPLAY_NAME}.app\"
                \"${FFMPEG_EXECUTABLE_REAL}\"
                \"Contents/Resources/bin\"
            RESULT_VARIABLE bundle_ffmpeg_result
        )
        if(NOT bundle_ffmpeg_result EQUAL 0)
            message(FATAL_ERROR \"Failed to bundle ffmpeg into ${APP_DISPLAY_NAME}.app\")
        endif()
    ")
endif()

# macdeployqt is NOT run here — it requires Qt frameworks to be present and
# is environment-specific. Run it manually in CI after cmake --install.

# ── CPack ──────────────────────────────────────────────────────────────────────
set(CPACK_PACKAGE_NAME "${APP_PRODUCT_NAME}")
set(CPACK_PACKAGE_VERSION "${PROJECT_VERSION}")
set(CPACK_PACKAGE_DESCRIPTION_SUMMARY "OwlSwitch Video Controller")
set(CPACK_PACKAGE_VENDOR "OwlSwitch")

set(CPACK_GENERATOR "DragNDrop")
set(CPACK_DMG_VOLUME_NAME "${APP_PRODUCT_NAME}")
set(CPACK_DMG_FORMAT "UDZO")

include(CPack)
