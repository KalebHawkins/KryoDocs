---
title: LiteLLM + vLLM Local Configuration Setup
date: 2026-12-02
description: Local AI for Chat and Embeddings. 
lastmod: 2026-12-02T21:53:17Z
draft: false
tags: [ai, tools, vllm, litellm, podman]
---

## Hardware

This local setup will be using a NVIDIA GeForce RTX 3060 12GB VRAM. 

## Architecture

The chat model is `Qwen/Qwen3-8B-AWQ`. Embeddings are served by Hugging Face Text Embeddings Inference (TEI) with `Qwen/Qwen3-Embedding-0.6B`.
LiteLLM provides an OpenAI-compatible gateway to both inference services and uses PostgreSQL for its database. Qdrant provides persistent vector storage separately from the LiteLLM gateway.
Everything is containerized and hosted with Podman.

The Compose stack is wired together like this. LiteLLM uses Compose service names to reach its backends; Qdrant is an independent service.

```
Clients
├── OpenAI-compatible API ──> litellm :4000
│   ├── chat-default ───────> vllm-chat :8000
│   │                         └── Qwen/Qwen3-8B-AWQ
│   ├── embedding-default ──> tei :80 (host :8081)
│   │                         └── Qwen/Qwen3-Embedding-0.6B
│   └── PostgreSQL ─────────> db :5432
└── Vector operations ──────> qdrant :6333

Persistent data
├── postgres_data volume ───> db
├── ./models ───────────────> vllm-chat and tei
└── ./qdrant ───────────────> qdrant
```

## Constraints

The 3060 has 12 GB of VRAM. vLLM is configured to use up to 75% of GPU memory, while TEI also requests GPU access. The Compose file starts both inference services together, so the available VRAM should be checked with `nvidia-smi` while the stack is loading.

For workloads that do not need chat and embeddings at the same time, they can be stopped individually and the remaining service can then use more of the available memory.

```powershell
podman compose stop tei
podman compose start tei

podman compose stop vllm
podman compose start vllm
```

## Podman

I am working on a Windows machine so I will start with installing the tools I need.

```powershell
winget install -e --id RedHat.Podman
winget install -e --id Python.Python.3.12
pip install podman-compose

# Confirm everything works
podman --version
podman-compose --version
```

> Note: Modern versions of Podman (4.1+) also include a built-in podman compose command (with a space instead of a hyphen). If you install Podman Desktop, it can automatically download and configure the official compose binary for you under Settings > Resources without needing Python.

We have to create the `/etc/cdi/nvidia.yaml` on our podman machine for it to be able to map `nvidia.com/gpu=all`. This is the CDI configuration file used by 
the `nvidia-ctk` command.

```powershell
podman machine ssh
```

```sh
curl -s -L https://nvidia.github.io/libnvidia-container/stable/rpm/nvidia-container-toolkit.repo | \
  sudo tee /etc/yum.repos.d/nvidia-container-toolkit.repo
sudo dnf install -y nvidia-container-toolkit
```

To actually generate the file.

```sh
sudo nvidia-ctk cdi generate --output=/etc/cdi/nvidia.yaml
nvidia-ctk cdi list
```

Back outside the podman machine session make sure podman can access the GPU we are going to run a container with `nvidia-smi`.

```powershell
podman run --rm `
    --device nvidia.com/gpu=all `
    nvidia/cuda:12.8.0-base-ubuntu22.04 `
    nvidia-smi
```

The output will look something like this.

```powershell
Wed Dec  2 22:36:18 2026
+-----------------------------------------------------------------------------------------+
| NVIDIA-SMI 620.67.01              KMD Version: 621.01        CUDA UMD Version: 13.5     |
+-----------------------------------------+------------------------+----------------------+
| GPU  Name                 Persistence-M | Bus-Id          Disp.A | Volatile Uncorr. ECC |
| Fan  Temp   Perf          Pwr:Usage/Cap |           Memory-Usage | GPU-Util  Compute M. |
|                                         |                        |               MIG M. |
|=========================================+========================+======================|
|   0  NVIDIA GeForce RTX 3060        On  |   00000000:0A:00.0  On |                  N/A |
|  0%   53C    P8             23W /  170W |    1561MiB /  12288MiB |      0%      Default |
|                                         |                        |                  N/A |
+-----------------------------------------+------------------------+----------------------+

+-----------------------------------------------------------------------------------------+
| Processes:                                                                              |
|  GPU   GI   CI              PID   Type   Process name                        GPU Memory |
|        ID   ID                                                               Usage      |
|=========================================================================================|
|    0   N/A  N/A              26      G   /Xwayland                             N/A      |
+-----------------------------------------------------------------------------------------+
```

## Start the Stack

Clone or open `litellm-lab`, then run Compose from the repository root.

```powershell
git clone https://github.com/KalebHawkins/litellm-lab.git
cd litellm-lab
```

```powershell
podman compose up -d
podman compose ps
```

The first startup downloads and loads the models. Follow the inference startup logs with:

```powershell
podman compose logs
```

The local services are available on these ports:

| Service | Address | Model or purpose |
| --- | --- | --- |
| vLLM | `http://localhost:8000/v1` | `chat-default` |
| TEI | `http://localhost:8081/v1` | `embedding-default` |
| LiteLLM | `http://localhost:4000/v1` | OpenAI-compatible gateway |
| Qdrant | `http://localhost:6333` | Vector database |

Model files are cached under `models/` and Qdrant data is persisted under `qdrant/`. Keep these directories between restarts unless a clean reset is intended.

## LiteLLM Configuration

LiteLLM routes public model names to the local containers. The gateway uses `vllm` and `tei` as service names because those names are resolved on the Compose network.

```yaml
model_list:
  - model_name: chat-default
    litellm_params:
      model: hosted_vllm/chat-default
      api_base: http://vllm:8000/v1
      api_key: sk-123456
  - model_name: embedding-default
    litellm_params:
      model: openai/embedding-default
      api_base: http://tei:80/v1
      api_key: sk-123456
```

The local LiteLLM master key is `sk-master-key`. This key is for local testing only and is defined in `compose.yaml`.

You can send requests directly to LiteLLM with an OpenAI-compatible client.

```powershell
$headers = @{
  Authorization = "Bearer sk-master-key"
  "Content-Type" = "application/json"
}

$body = @{
  model = "chat-default"
  messages = @(
    @{
      role = "user"
      content = "Explain LiteLLM in one sentence."
    }
  )
} | ConvertTo-Json -Depth 5

Invoke-RestMethod `
  -Uri "http://localhost:4000/v1/chat/completions" `
  -Method Post `
  -Headers $headers `
  -Body $body
```

To request an embedding through LiteLLM:

```powershell
$body = @{
  model = "embedding-default"
  input = "Hello, World!"
} | ConvertTo-Json

Invoke-RestMethod `
  -Uri "http://localhost:4000/v1/embeddings" `
  -Method Post `
  -Headers $headers `
  -Body $body
```

## Run the Smoke Test

The repository includes a Python 3.12 smoke test. It verifies chat and embeddings directly against vLLM and TEI, verifies both routes through LiteLLM, and tests creating, storing, querying, and deleting a temporary Qdrant collection.

Install `uv`, if it is not already available:

```powershell
winget install -e --id astral-sh.uv
```

Then run the test from the repository:

```powershell
cd scripts\stack-smoke-test
uv sync
uv run stack-smoke-test
```

A successful run should report successful chat responses from vLLM and LiteLLM, 1024-dimensional embeddings from TEI and LiteLLM, and a successful Qdrant point round trip.

## Common Operations

Check container status and health:

```powershell
podman compose ps
podman compose logs litellm
podman compose logs vllm
podman compose logs tei
podman compose logs qdrant
```

Restart a single service after changing its Compose or model configuration:

```powershell
podman compose up -d --force-recreate vllm
```

Stop the stack while preserving the model cache and Qdrant data:

```powershell
podman compose down
```

Remove the persisted state for a clean reset:

```powershell
Remove-Item -Recurse -Force models, qdrant
podman compose up -d
```

Only remove `models/` or `qdrant/` if their cached data is safe to discard. The next startup will download the models again.

## Troubleshooting

### vLLM or TEI does not start

Check GPU visibility and container logs:

```powershell
podman run --rm `
  --device nvidia.com/gpu=all `
  nvidia/cuda:12.8.0-base-ubuntu22.04 `
  nvidia-smi

podman compose logs vllm
podman compose logs tei
```

Verify the CDI configuration inside the Podman machine:

```powershell
podman machine ssh
sudo nvidia-ctk cdi list
```

Model startup can take several minutes on the first run while Hugging Face files are downloaded and loaded.

### LiteLLM cannot reach a model

LiteLLM communicates with vLLM and TEI by Compose service name, not `localhost`. Check that `litellm/config.yaml` uses `http://vllm:8000/v1` and `http://tei:80/v1`, then restart LiteLLM:

```powershell
podman compose up -d --force-recreate litellm
podman compose logs litellm
```

### Podman reports that Compose is unavailable

Modern Podman installations use `podman compose`; older setups or `podman-compose` installations use `podman-compose`.

```powershell
podman compose version
podman-compose --version
```

