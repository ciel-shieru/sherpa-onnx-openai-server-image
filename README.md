# sherpa-onnx-openai-server-image

CI pipeline and Dockerfile for the `sherpa-onnx-openai-server` fork with the merged voice service (Kokoro TTS + Qwen3-ASR).

- Source: https://github.com/ciel-shieru/sherpa-onnx-openai-server (pinned commit in `.github/workflows/build.yaml` and `Dockerfile`).
- Image: `ghcr.io/ciel-shieru/sherpa-onnx-openai-server-image:cuda` (GITHUB_TOKEN can only push images matching the workflow repo's name).
- This repository is intentionally separate from the source repo; it is planned to be copied into `jjgadgets/containers` as an app (layout mirrors `apps/sglang-omni`: `Dockerfile`, `metadata.yaml`, `ci/`).

## Layout

- `Dockerfile` — self-contained CUDA image: digest-pinned `rust:1.100.1-bookworm` builder and `nvidia/cuda:12.6.3-cudnn-runtime-ubuntu22.04` runtime, sha256-verified sherpa-onnx v2.0.4 CUDA prebuilt, fork fetched at the pinned commit, `ffmpeg` + `bzip2` + `tar` in the runtime for audio decode and model-tarball staging.
- `metadata.yaml` — containers-app metadata (tests disabled initially).
- `ci/latest.sh` — version-flow helper adapted from `apps/sglang-omni/ci/latest.sh`.
- `.github/workflows/build.yaml` — `test` (cargo test of the pinned fork source in the digest-pinned rust image, with ffmpeg installed so the transcriptions decode tests really run), `build` (docker/build-push-action, tags `cuda` and `cuda-<sha>`), `smoke` (runs the published image with `MOCK_TTS=true MOCK_ASR=true`, exercises `/healthz`, `/v1/models`, `/v1/audio/speech`, and `/v1/audio/transcriptions`).

## Pins

- sherpa-onnx prebuilt: v2.0.4 CUDA 12.x/cuDNN 9.x/onnxruntime 1.28.2 linux-x64 GPU, sha256 `2667bc0a9994d4cf07d3f212bf968a5bef7e4a2a989a80e689d345a9defd1cb1`.
- Builder image: `rust:1.100.1-bookworm@sha256:0a933300da219c824fb1c34a4ffef9a6579eaab7ddbf175c3f8db68ddab345c6` (amd64 manifest digest; sherpa-onnx 2.0.4's lock needs rustc >= 1.88).
- Runtime image: `nvidia/cuda:12.6.3-cudnn-runtime-ubuntu22.04@sha256:46cb48a4abfbc40c836fe57bc05a07101b6458fffc63bbdfd6a50db98c9358bd` (amd64 manifest digest).
- Fork source: pinned commit SHA, fetched with `git fetch --depth 1 origin <sha>` (arbitrary SHAs cannot be clone --depth 1'd).

## Runtime configuration

The image keeps the upstream env contract (`BIND_ADDR`, `SHERPA_ONNX_PROVIDER`, `SHERPA_ONNX_NUM_THREADS`, `MAX_CONCURRENT_SYNTHESIS`) and adds `MAX_CONCURRENT_INFERENCE=1` plus the ASR variables (`ASR_MODEL_DIR`, `ASR_CONV_FRONTEND`, `ASR_ENCODER`, `ASR_DECODER`, `ASR_TOKENIZER`, `ASR_MAX_TOTAL_LEN`, `ASR_MAX_NEW_TOKENS`, `ASR_MODEL_ALIASES`). See the fork README for details.

Model weights are mounted at runtime (Kokoro via `MODEL_DIR`, Qwen3-ASR via `ASR_MODEL_DIR`); nothing model-related is baked in.
