# ollama

Local LLM runtime ([Ollama](https://ollama.com)) as a **host-level app**: once per
server, stack and container `ollama`, customer `_host_`.

- Image: `ollama/ollama:<version>` (CPU) or `ollama/ollama:<version>-rocm` (AMD GPU), pinned.
- No published port and no Traefik route: the Ollama API has no login.
- All values are in the stack .env (SPRW_OLLAMA_*); compose.yaml only references them, no fixed values.
- Clients (the AI apps of every customer, for example a web UI stack) join the internal network `ollama-shared`
  (`10.19.22.0/24`) and use `http://ollama:11434`.
- Model downloads go through the stack's own bridge network `ollama_egress`.
- Models are stored in `/opt/docker-data/_host_/ollama/models`. They are large and can be
  downloaded again, so they are not part of a backup.

## Options

| Variable | Values | Default | Meaning |
|---|---|---|---|
| `OLLAMA_VERSION` | tag | `0.40.24` | pinned image version |
| `GPU` | `none`, `amd` | `none` | `amd` = ROCm image, `/dev/kfd` + `/dev/dri`, groups `video` and `render` |
| `MEM_LIMIT` | e.g. `8g`, `96g` | `8g` | container memory limit; a model needs about its file size in RAM |
| `KEEP_ALIVE` | e.g. `5m`, `1h`, `-1` | `5m` | how long a model stays loaded |
| `NETWORK` / `SUBNET` | name / CIDR | `ollama-shared` / `10.19.22.0/24` | internal client network |
| `VOLUME_MODE` | `bind`, `named_bind`, `managed` | `bind` | model storage |

## AMD GPU (ROCm)

The host needs the `amdgpu` kernel driver with firmware, so that `/dev/kfd` and
`/dev/dri/renderD*` exist. Check with:

```bash
ls -la /dev/kfd /dev/dri
```

`install.sh` stops with `GPU=amd` if one of them is missing.

## After the start

```bash
docker exec ollama ollama pull <model>
docker exec ollama ollama list
docker exec ollama ollama ps        # shows whether the model runs on GPU or CPU
```
