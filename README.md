# Site Guard Releases

Public release distribution repository for Site Guard.

This repository contains install and update artifacts only. The Site Guard source code is private.

## Available Downloads

Latest release assets:

- `siteguard-agent-linux-x64.zip`
- `siteguard-cloud-linux-x64.zip`
- `install-agent.sh`
- `update-agent.sh`
- `install-cloud.sh`
- `update-cloud.sh`

## Install Site Guard Agent

Use this on a customer Ubuntu VM that will run the Site Guard Agent.

```bash
curl -fsSL -o install-agent.sh https://raw.githubusercontent.com/JackKelley805/siteguard-releases/main/install-agent.sh
chmod +x install-agent.sh
./install-agent.sh
