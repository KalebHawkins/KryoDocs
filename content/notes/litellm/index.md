---
title: Litellm + vLLM Local Configuration Setup
date: 2026-12-02
description: Local AI for Chat and Embeddings. 
lastmod: 2026-12-02T21:53:17Z
draft: true
tags: [ai, tools, vllm, litellm, podman]
---

## Hardware

This local setup will be using a NVIDIA GeForce RTX 3060 12GB VRAM. 

## Models

The models chosen for this will be `Qwen/Qwen2.5-7B-Instruct` for chat and `BAAI/bge-base-en-v1.5` for embeddings. I will also be using a vector store called `Qdrant`.

The overall architecture will look like this.

```
podman-compose
├── litellm
├── vllm-chat
│     └── Qwen2.5-7B-Instruct
│
├── vllm-embeddings
│     └── BAAI/bge-base-en-v1.5
│
├── qdrant
```

## Constraints

I'm not working with very much GPU power so I will not be running the LLMs concurrently instead we will be using swapping. This is
fine for me because emeddings will not be used very frequently.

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

# To test that it worked.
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

```poweshell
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


