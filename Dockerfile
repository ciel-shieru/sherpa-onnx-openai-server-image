# syntax=docker/dockerfile:1
#
# CUDA image for the sherpa-onnx-openai-server fork (TTS + Qwen3-ASR).
#
# Pinning rationale:
# - Both stage images are digest-pinned (amd64 manifest digests, resolved
#   2026-12-23 via the Docker Hub registry API). Renovate-style note: when
#   bumping, re-resolve the amd64 digest of the new tag the same way.
# - The sherpa-onnx prebuilt is sha256-verified before extraction.
# - The fork source is pinned to an exact commit (git fetch of an arbitrary
#   SHA; clone --depth 1 cannot target one). See the sglang-omni Dockerfile
#   precedent in jjgadgets/containers.
#
# Model weights are NOT baked in. Mount a Kokoro TTS directory via MODEL_DIR
# and a Qwen3-ASR directory via ASR_MODEL_DIR at container start.
#
# Build context: this repository. The pipeline passes build-args SOURCE_REPO,
# SOURCE_REF, VERSION, SHERPA_ONNX_PREBUILT_URL, SHERPA_ONNX_PREBUILT_SHA256.

ARG BUILDER_IMAGE=rust:1.100.1-bookworm@sha256:0a933300da219c824fb1c34a4ffef9a6579eaab7ddbf175c3f8db68ddab345c6
ARG RUNTIME_IMAGE=nvidia/cuda:12.6.3-cudnn-runtime-ubuntu22.04@sha256:46cb48a4abfbc40c836fe57bc05a07101b6458fffc63bbdfd6a50db98c9358bd
ARG DEFAULT_PROVIDER=cuda

FROM ${BUILDER_IMAGE} AS builder
WORKDIR /app

ARG SHERPA_ONNX_PREBUILT_URL=https://github.com/k2-fsa/sherpa-onnx/releases/download/v2.0.4/sherpa-onnx-v2.0.4-cuda-12.x-cudnn-9.x-onnxruntime1.28.2-linux-x64-gpu.tar.bz2
ARG SHERPA_ONNX_PREBUILT_SHA256=2667bc0a9994d4cf07d3f212bf968a5bef7e4a2a989a80e689d345a9defd1cb1
ARG SOURCE_REPO=https://github.com/ciel-shieru/sherpa-onnx-openai-server
# Placeholder during development; the pipeline overrides it with the fork's
# merge commit on main.
ARG SOURCE_REF=4695afd85f31505851f7ff0ab2d00fc1b3b15e8f

RUN apt-get -o Acquire::Retries=5 update \
    && apt-get -o Acquire::Retries=5 install -y --no-install-recommends ca-certificates curl bzip2 tar git \
    && rm -rf /var/lib/apt/lists/*

# Download and verify the sherpa-onnx CUDA shared prebuilt before extraction.
RUN mkdir -p /opt/sherpa-onnx-prebuilt \
    && curl -fsSL "$SHERPA_ONNX_PREBUILT_URL" -o /tmp/sherpa-onnx-prebuilt.tar.bz2 \
    && echo "$SHERPA_ONNX_PREBUILT_SHA256  /tmp/sherpa-onnx-prebuilt.tar.bz2" | sha256sum -c - \
    && tar -xjf /tmp/sherpa-onnx-prebuilt.tar.bz2 -C /opt/sherpa-onnx-prebuilt --strip-components=1 \
    && rm -f /tmp/sherpa-onnx-prebuilt.tar.bz2 \
    && cd /opt/sherpa-onnx-prebuilt/lib \
    && for lib in lib*.so.*; do ln -sf "$lib" "${lib%%.so.*}.so"; done

# Fetch the exact pinned commit. --depth 1 clone cannot target an arbitrary
# SHA, so use init + fetch --depth 1 origin <sha> + checkout FETCH_HEAD.
RUN git init /src \
    && git -C /src remote add origin "$SOURCE_REPO" \
    && git -C /src fetch --depth 1 origin "$SOURCE_REF" \
    && git -C /src checkout --detach FETCH_HEAD \
    && cp -r /src/src /src/Cargo.toml /src/Cargo.lock /app/

# Build against the prebuilt shared libraries, as upstream does.
ENV SHERPA_ONNX_LIB_DIR=/opt/sherpa-onnx-prebuilt/lib
RUN cargo build --release --locked --no-default-features --features native-shared

FROM ${RUNTIME_IMAGE}
ARG DEFAULT_PROVIDER=cuda
ARG VERSION=dev
# Declared here too so the OCI label below can reference it (stage-local ARGs).
ARG SHERPA_ONNX_PREBUILT_SHA256=""
RUN apt-get -o Acquire::Retries=5 update \
    && apt-get -o Acquire::Retries=5 install -y --no-install-recommends ca-certificates curl ffmpeg libgomp1 bzip2 tar \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY --from=builder /app/target/release/sherpa-onnx-openai-server /usr/local/bin/sherpa-onnx-openai-server
COPY --from=builder /app/target/release/*.so* /usr/local/lib/
RUN ldconfig

LABEL org.opencontainers.image.source="https://github.com/ciel-shieru/sherpa-onnx-openai-server" \
      org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.base.name="nvidia/cuda:12.6.3-cudnn-runtime-ubuntu22.04" \
      org.opencontainers.image.sherpa-onnx.prebuilt-sha256="${SHERPA_ONNX_PREBUILT_SHA256}"

ENV BIND_ADDR=0.0.0.0:8080 \
    SHERPA_ONNX_PROVIDER=${DEFAULT_PROVIDER} \
    SHERPA_ONNX_NUM_THREADS=1 \
    MAX_CONCURRENT_SYNTHESIS=1 \
    MAX_CONCURRENT_INFERENCE=1

EXPOSE 8080
ENTRYPOINT ["sherpa-onnx-openai-server"]
