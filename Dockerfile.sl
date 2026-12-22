# syntax=docker/dockerfile:1
# live1
FROM ghcr.io/careers-eng/avatar-engine-image@sha256:dec3ca9c848da05c6e88cdc423af6d6358c15a4770de95aeda9f86de8d54abb5
RUN /opt/av/venv-fh/bin/python -m venv /opt/av/queue \
 && /opt/av/queue/bin/python -m pip install --no-cache-dir --disable-pip-version-check runpod==2.4.1 \
 && /opt/av/queue/bin/python -m pip check \
 && /opt/av/queue/bin/python -c "from runpod.serverless.modules.rp_progress import AsyncClientSession, _async_progress_update" \
 && /opt/av/venv-fh/bin/python -c "import torch, av, aiohttp, soxr; assert torch.__version__ == '2.7.1+cu128'"
# BuildKit expands the checked release asset directly into its final layer.
ADD live-cache-5090-split.tgz /opt/av/inductor_cache/
RUN test -d /opt/av/inductor_cache/triton && test -d /opt/av/inductor_cache/fxgraph
EXPOSE 7860
