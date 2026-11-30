# Project notes

## Low disk space

The development machine's root volume is small and often over 90% full. A full image build fills it, and Docker
then fails with `no space left on device` part way through.

- Always check free space with `df -h /` before running anything that uses Docker (a build, a pull, an act run,
  `task test:*`, `task ci:*`; `task lint` pulls only two small linter images), and report the number. If less
  than 10 GB is free, don't run it: say so and ask.
  Builds keep growing while they run, so check again before starting the next step of a sequence.
- Don't run anything that builds or pulls the full images locally:
  - `task build:gcp`, `task build:aws`, `task build:all`
  - `task test:gcp`, `task test:aws`, `task test:all` (they need those images)
  - `docker build` / `docker pull` of large images
- Let the pull request's CI do the full multi-platform builds instead. Under act the image build jobs are skipped
  (`.actrc` passes `.github/act-event.json`), so under `act` only `changes`, `lint` and `verify` run; `build` and
  `merge` never do.
- Never delete Docker images, volumes or build cache to make room without asking first.

## Local checks before a commit

This overrides the global rule to run `task test:ci` before every commit proposal: in this repo it builds the base
image (about 4-5 GB), so it is reserved for major refactors.

- Default: `task lint` (pre-commit hooks plus actionlint). No image builds, but it needs Docker for the hadolint
  and actionlint images. It needs `shellcheck` on PATH, and checks `.devcontainer/devcontainer.json` only when the
  `devcontainer` CLI is installed.
- Workflow edits: `act` is optional (`act push -W .github/workflows/ci.yml -j lint` runs only the lint job, with no
  image build). Offer it; don't require it.
- After a major refactor, ask the user whether to build and test the base image locally (`task test:ci`, then
  `task ci:local` if workflows changed) or leave it to the PR's CI. A major refactor is:
  - restructuring the Dockerfile: moving, merging or splitting layers or stages, or changing the base image;
  - changing the user or shell setup, or the logic of `verify-installation.sh`;
  - non-trivial changes to the `scripts/` that run during the build.
- Version bumps, workflow edits and docs changes aren't major; CI covers them. Say which checks were skipped.
- After a local build, remove the images it created (`docker rmi devops-base base-image`) once you've asked.

## When CI runs

- One workflow, `ci.yml` (`CI`), runs on pushes to `main`, pull requests to `main`, the weekly schedule and
  manual runs.
  `lint` always runs. The `changes` job decides whether the image jobs (`verify`, `build`, `merge`) run: only when
  an image input changed (`Dockerfile`, `.dockerignore`, `aqua.yaml`, `scripts/**`, `ci.yml` or
  `.github/actions/**`), and always on the schedule, manual runs and when there's no base commit to compare
  against (a new branch or a force push). If the build needs a new input file, add it to `IMAGE_INPUTS` at the top
  of `ci.yml`.
- Pull request runs cancel older ones; `main` runs are never cancelled, so a docs-only push can't cancel a publish.
  `merge` runs one publish per image at a time and tags `:latest` only if no image input changed on `main` since its
  commit.
- `verify` scans the base image with Trivy, and on main `build` scans each amd64 digest before `merge` tags it.
  A fixable CRITICAL fails the run. Pin `aquasecurity/trivy-action` by commit SHA and keep its `version:` explicit
  (the March 2026 tag hijack, GHSA-69fq-xp46-6x23). To scan locally, scan the published images with
  `--image-src remote` instead of pulling them.
- `[skip ci]` (or `[ci skip]`, `[no ci]`, `[skip actions]`, `[actions skip]`) in the head commit message skips
  every workflow for that push or pull request, lint included. Use it only for changes the `changes` job wouldn't
  already skip and that can't change behaviour, such as a comment-only edit in an image input. Never on commits
  that change what the image or a workflow does.
