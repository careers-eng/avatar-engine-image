# syntax=docker/dockerfile:1
# AI avatar engine pod image: SoulX-FlashHead Pro + GFPGAN teeth pass, everything pre-installed in /opt/av.
# Pods start with SSH (key from the PUBLIC_KEY env var, as RunPod passes it) and need no install step.
FROM ubuntu:22.04
LABEL org.opencontainers.image.source=https://github.com/careers-eng/avatar-engine-image
ENV DEBIAN_FRONTEND=noninteractive AV_ROOT=/opt/av UV_PYTHON_INSTALL_DIR=/opt/av/python UV_HTTP_TIMEOUT=300 \
    UV_LINK_MODE=copy PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin
RUN apt-get update && apt-get install -y --no-install-recommends ffmpeg git curl wget ca-certificates openssh-server \
        build-essential libgl1 libglib2.0-0 && rm -rf /var/lib/apt/lists/* \
 && curl -LsSf https://astral.sh/uv/install.sh | env UV_INSTALL_DIR=/usr/local/bin sh \
 && mkdir -p /run/sshd /root/.ssh && chmod 700 /root/.ssh \
 && sed -i 's/#\?PermitRootLogin.*/PermitRootLogin prohibit-password/; s/#\?PasswordAuthentication.*/PasswordAuthentication no/' /etc/ssh/sshd_config

# layer 1: Python + torch (cu128 wheels bring their own CUDA libraries; only the host driver is needed)
RUN git clone -q https://github.com/Soul-AILab/SoulX-FlashHead.git /opt/av/SoulX-FlashHead \
 && uv venv -q -p 3.10 /opt/av/venv-fh \
 && . /opt/av/venv-fh/bin/activate \
 && uv pip install -q torch==2.7.1 torchvision==0.22.1 torchaudio==2.7.1 --index-url https://download.pytorch.org/whl/cu128 \
 && rm -rf /root/.cache

# layer 2: FlashHead requirements, xfuser, GFPGAN, flash-attention (prebuilt wheel)
RUN . /opt/av/venv-fh/bin/activate && cd /opt/av/SoulX-FlashHead \
 && grep -vE '^(nvidia-nccl-cu12|#|gradio)' requirements.txt | sed -E 's/^mediapipe==.*/mediapipe/' > /tmp/req.txt \
 && uv pip install -q -r /tmp/req.txt "xfuser==0.4.3" ninja packaging wheel setuptools gfpgan basicsr facexlib huggingface_hub \
 && ABI=$(python -c "import torch; print('TRUE' if torch._C._GLIBCXX_USE_CXX11_ABI else 'FALSE')") \
 && uv pip install -q "https://github.com/Dao-AILab/flash-attention/releases/download/v2.8.0.post2/flash_attn-2.8.0.post2+cu12torch2.7cxx11abi${ABI}-cp310-cp310-linux_x86_64.whl" \
 && sed -i 's/from torchvision.transforms.functional_tensor import rgb_to_grayscale/from torchvision.transforms.functional import rgb_to_grayscale/' \
        /opt/av/venv-fh/lib/python3.10/site-packages/basicsr/data/degradations.py \
 && mkdir -p /opt/av/models \
 && wget -q -O /opt/av/models/GFPGANv1.4.pth https://github.com/TencentARC/GFPGAN/releases/download/v1.3.0/GFPGANv1.4.pth \
 && wget -q -O /opt/av/models/face_detection_yunet_2023mar.onnx https://github.com/opencv/opencv_zoo/raw/main/models/face_detection_yunet/face_detection_yunet_2023mar.onnx \
 && python -c "from gfpgan import GFPGANer; GFPGANer(model_path='/opt/av/models/GFPGANv1.4.pth', upscale=1, arch='clean', channel_multiplier=2, bg_upsampler=None); import flash_attn, torch; print('env ok', torch.__version__)" \
 && rm -rf /root/.cache

# layer 3: model weights (Pro only)
RUN . /opt/av/venv-fh/bin/activate && cd /opt/av/SoulX-FlashHead && python - <<'PY' && rm -rf /root/.cache
from huggingface_hub import snapshot_download
snapshot_download("Soul-AILab/SoulX-FlashHead-1_3B", local_dir="models/SoulX-FlashHead-1_3B",
                  allow_patterns=["Model_Pro/*", "VAE_Wan/*", "*.json"])
snapshot_download("facebook/wav2vec2-base-960h", local_dir="models/wav2vec2-base-960h",
                  allow_patterns=["*.json", "*.txt", "model.safetensors"])
import os
for f in ["models/SoulX-FlashHead-1_3B/Model_Pro/diffusion_pytorch_model.safetensors",
          "models/SoulX-FlashHead-1_3B/VAE_Wan/Wan2.1_VAE.pth", "models/wav2vec2-base-960h/model.safetensors"]:
    assert os.path.getsize(f) > 1000, f
print("models ok")
PY

RUN echo ok > /opt/av/setup.ok && du -sh /opt/av/*
COPY start.sh /start.sh
RUN chmod +x /start.sh
EXPOSE 22
CMD ["/start.sh"]
