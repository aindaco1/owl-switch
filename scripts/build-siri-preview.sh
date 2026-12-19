#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
platform="${PLATFORM:-$PWD/shared/dust-wave-platform}"
actions=(PauseLocalPlaybackIntent ResumeLocalPlaybackIntent ReplayLocalMomentIntent PromoteKaraokeSongIntent)
stage="$(node "$platform/scripts/build-mac-intent-object.mjs" OwlPlayback 26.0 \
    siri/PlaybackIntents.swift siri/Host.h "${actions[@]}")"
echo "Siri development stage $stage"
# This build never uses the normal Resources symlink to the checkout.
export CI=1
cmake -S . -B "$stage/qt" -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=26.0 \
    -DCMAKE_BUILD_TYPE=Debug -DOWL_SIRI_STAGE="$stage" -DBUILD_TESTING=OFF \
    -DCMAKE_PREFIX_PATH="$(brew --prefix qt)" -DAPP_BUNDLE_IDENTIFIER=xyz.dustwave.owlswitch.siripilot
cmake --build "$stage/qt" --target owlswitch --parallel 5
OWL_MACOS_TARGET=26.0 ./scripts/macos_prepare_release_bundle.zsh "$stage/qt" "$stage/install" "$PWD" "$(brew --prefix qt)"
app="$stage/install/OwlSwitch.app"
cmp "$stage/Metadata.appintents/extract.actionsdata" "$app/Contents/Resources/Metadata.appintents/extract.actionsdata"
node "$platform/scripts/check-siri-preview.mjs" --new "$app" 26.0 "${actions[@]}"
echo "$app"
