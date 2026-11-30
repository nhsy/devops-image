# DevOps Image

[![Build and Push](https://github.com/nhsy/devops-image/actions/workflows/main.yml/badge.svg)](https://github.com/nhsy/devops-image/actions/workflows/main.yml)
[![Lint](https://github.com/nhsy/devops-image/actions/workflows/lint.yml/badge.svg)](https://github.com/nhsy/devops-image/actions/workflows/lint.yml)

## Introduction

The aim of this container image is to provide a baseline devops environment for usage across multiple projects.

Logins and settings for gcloud, AWS, ssh and terraform are kept separate from the host OS home folder.

The Dockerfile builds a shared `base` stage and two variants on top of it.

The `base` stage pre-installs:

* git, curl, jq, vim, tree, zip/unzip, gnupg, htop
* zsh + oh-my-zsh (the entrypoint shell for both variants)
* python3 + pip, Node.js
* pre-commit
* kubectl
* packer
* terraform
* terraform-docs
* terragrunt
* tflint
* go-task
* Claude Code, Codex, GitHub Copilot and Antigravity (`agy`) CLIs

`gcp-devops` adds:

* gcloud SDK
* gke-gcloud-auth-plugin

`aws-devops` adds:

* AWS CLI v2
* Session Manager plugin
* boto3, cfn-lint

## Pre-Requisites

A suitable docker environment is needed to run the image:

* Docker CE for Linux
* Docker Desktop for macOS or Windows
* Windows + WSL2 + Ubuntu VM + Docker CE

## Getting the image

The images are published to GitHub Container Registry, for amd64 and arm64 (Apple Silicon gets arm64):

```shell
docker pull ghcr.io/nhsy/gcp-devops-image:latest
docker pull ghcr.io/nhsy/aws-devops-image:latest
```

* `:latest` is the last good build of `main`: it only moves after the image passes its tests and the
  [vulnerability scan](#vulnerability-scanning).
* `:<sha8>` (the first 8 characters of a commit on `main`) pins one build.
* The images are rebuilt weekly, so `docker pull` again to pick up tool and security updates.

Browse the tags on the [packages page](https://github.com/nhsy?tab=packages&repo_name=devops-image).

## Using the image

The image runs as the `devops` user (home `/home/devops`) with UID/GID 1000, so files in bind mounts
match the usual host user.

[`scripts/docker-start.sh`](scripts/docker-start.sh) starts a shell with the current folder mounted at `/work`.
Copy it somewhere on your `PATH`, then run it from your project folder:

```shell
docker-start.sh                                         # ghcr.io/nhsy/gcp-devops-image:latest
docker-start.sh ghcr.io/nhsy/aws-devops-image:latest    # or any other image or tag
```

* Each project gets its own `.config` (gcloud), `.ssh`, `.aws` and `.terraformrc`, kept outside the project
  folder so they can't be committed by accident:
  `${XDG_STATE_HOME:-~/.local/state}/devops-image/<folder>-<checksum>/`. The checksum of the folder's path keeps
  two projects with the same name apart. Delete that folder to reset a project's logins.
* The script doesn't pull. Run `docker pull` to update the image.
* Earlier versions kept those files inside the project folder. If they're still there, the script says so and
  prints the `mv` command to move them; it doesn't move credentials itself.

## Dev Container

The repository includes a [Dev Container](https://containers.dev) in `.devcontainer/`, using the published
`ghcr.io/nhsy/gcp-devops-image:latest`. Open the repository in VS Code and choose **Reopen in Container**, or use
the [Dev Container CLI](https://github.com/devcontainers/cli):

```shell
devcontainer up --workspace-folder .
devcontainer exec --workspace-folder . zsh
```

* You work as `devops`. The container itself starts as root only so the Docker feature can set up the socket.
* The repository is mounted at `~/work/<folder name>` (here `/home/devops/work/devops-image`), and the zsh prompt
  starts with a cyan `[devcontainer]` tag, so it's clear which shell is in the container.
* The `docker-outside-of-docker` feature gives you the host's Docker, so `task lint` and `task test:*` work
  inside the container. The host's Docker resolves bind mounts against host paths, so the container sets
  `LOCAL_WORKSPACE_FOLDER` to the repository's host path, and tasks mount `"${LOCAL_WORKSPACE_FOLDER:-$PWD}"`
  (`$PWD` on the host, where the variable is unset). A `docker run -v "$PWD":...` typed in the container would
  mount an empty folder instead.
* `act` isn't in the image, so run `task ci:list` and `task ci:local` on the host.
* gcloud and AWS logins live in the named volumes `devops-image-config` and `devops-image-aws`, so they survive
  container rebuilds. Remove the volumes to sign out.
* For the AWS tools, change `image` to `ghcr.io/nhsy/aws-devops-image:latest`.
* Run `pre-commit install` on the host, not in the container: the hook it writes records the path of the
  Python that installed it, and the container's path doesn't exist on the host.

To use the image in another project, a minimal `.devcontainer/devcontainer.json` is below. `${devcontainerId}`
is stable per project folder, so each project keeps its own logins:

```jsonc
{
  "image": "ghcr.io/nhsy/gcp-devops-image:latest",
  "remoteUser": "devops",
  "mounts": [
    "source=devops-config-${devcontainerId},target=/home/devops/.config,type=volume",
    "source=devops-aws-${devcontainerId},target=/home/devops/.aws,type=volume"
  ]
}
```

## Vulnerability scanning

CI scans the images with [Trivy](https://trivy.dev) and uploads the HIGH and CRITICAL findings that have a fix
to the repository's Security tab, with a table in each job summary.

* Every image build scans the base image before any other image is built.
* On `main`, and on the weekly rebuild, each image's amd64 build is scanned by digest before it is tagged.
* A CRITICAL vulnerability with a fix available fails the run, so `:latest` stays on the last good image.
  HIGH findings are reported only.

## CLI Tool Management

This project uses [Aqua](https://aquaproj.github.io/) to manage CLI tool versions (Terraform, Kubectl, Packer, etc.).

All tool versions are defined in [aqua.yaml](aqua.yaml).

To update a tool version, simply amend `aqua.yaml` and rebuild the image.

## Customising the image

Amend the version values in `aqua.yaml` for Aqua-managed tools.

For Python packages, update the `pip install` commands in the `Dockerfile`.

For System packages, update the `apt-get install` commands in the `Dockerfile`.

## Building the image

Using Taskfile (recommended):

```bash
task build:aws
# or
task build:gcp
# or build both
task build:all
```

Or using Docker directly:

```bash
docker build --pull --force-rm --no-cache --tag aws-devops --target aws-devops .
# or
docker build --pull --force-rm --no-cache --tag gcp-devops --target gcp-devops .
```

## Testing the image

```bash
task test:gcp
task test:aws
# or test both
task test:all
```

## Troubleshooting

The Dockerfile uses the auto populated ARG `TARGETARCH`.

If errors are encountered during `docker build` please check this value is being set to either `amd64` or
`arm64` in the build output.

<https://docs.docker.com/engine/reference/builder/#automatic-platform-args-in-the-global-scope>

<https://www.docker.com/blog/faster-multi-platform-builds-dockerfile-cross-compilation-guide/>
