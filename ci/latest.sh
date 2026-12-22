#!/usr/bin/env bash
# Resolve the latest k2-fsa/sherpa-onnx release tag for the version flow.
# Adapted from jjgadgets/containers/apps/sglang-omni/ci/latest.sh: this image
# does not track an upstream application release; it tracks the sherpa-onnx
# version whose prebuilt libraries it links. Biohazard pins the built image
# digest regardless of this output. To move the image to a new sherpa-onnx
# release deliberately: resolve the tag, pick the CUDA 12.x GPU asset for. Note: this image is pinned to a concrete release (currently v2.0.4); k2-fsa's releases/latest is the rolling 'nightly' tag, which must NOT be adopted blindly.
# linux-x64, stream-compute its sha256 (curl -sL <url> | sha256sum), and update
# SHERPA_ONNX_PREBUILT_URL / SHERPA_ONNX_PREBUILT_SHA256 in .github/workflows/
# build.yaml and the Dockerfile ARG defaults.
channel=$1

if [[ "${channel}" == "stable" ]]; then
    version="$(curl -sX GET "https://api.github.com/repos/k2-fsa/sherpa-onnx/releases/latest" | jq --raw-output '.tag_name' 2>/dev/null)"
fi
version="${version#*v}"
version="${version#*release-}"
printf "%s" "${version}"
