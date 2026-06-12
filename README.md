# Site Guard Agent Releases

Public release distribution repository for the Site Guard Agent.

This repository contains customer-agent install and update artifacts only. The Site Guard cloud server, backend source code, and deployment files are private.

## Available Downloads

Latest release assets:

- `siteguard-agent-linux-x64.zip`
- `install-agent.sh`
- `update-agent.sh`

## Install Site Guard Agent

Run this on the customer Ubuntu VM that will host the Site Guard Agent.

```bash
curl -fsSL -o install-agent.sh https://raw.githubusercontent.com/JackKelley805/siteguard-releases/main/install-agent.sh
chmod +x install-agent.sh
./install-agent.sh
