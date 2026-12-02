# nix-env

My reusable Nix dev environments. One repo that defines my toolchains (JDK, Maven, Quarkus, …) and pins them to a single nixpkgs version, so every project and every machine gets the **exact same tools** — and they are only downloaded once.

- [How it works](#how-it-works)
- [Repo layout](#repo-layout)
- [Prerequisites](#prerequisites)
- [Quick start](#quick-start)
- [The `nixinit` shortcut](#the-nixinit-shortcut)
- [Starting a new Quarkus project](#starting-a-new-quarkus-project)
- [Daily workflow](#daily-workflow)
- [Updating tool versions](#updating-tool-versions)
- [Adding a new environment](#adding-a-new-environment)
- [Avoiding re-downloads](#avoiding-re-downloads)
- [Editor (Zed)](#editor-zed)
- [Troubleshooting](#troubleshooting)
- [Cheat sheet](#cheat-sheet)

## Environments

| Name | Tools |
|---|---|
| `quarkus` | JDK 21, Maven, Quarkus CLI |
| `cv-rocm` | Python + PyTorch (ROCm, AMD GPU), torchvision, EasyOCR, OpenCV, pypdfium2, python-docx, ReportLab, rocminfo, rocm-smi |

---

## How it works

This repo stores **recipes, not packages**.

```
This repo (GitHub)                 cache.nixos.org                     Your machine
┌──────────────────────────┐       ┌───────────────────────────┐       ┌──────────────┐
│ flake.nix  "I want jdk21,│ Nix   │ prebuilt binaries for the │ fetch │ /nix/store/  │
│            maven, quarkus"│ ────► │ exact nixpkgs version in  │ ────► │ (local copy, │
│ flake.lock "nixpkgs @    │       │ flake.lock                │ once  │  shared by   │
│            2786a2a"      │       └───────────────────────────┘       │  projects)   │
└──────────────────────────┘                                           └──────────────┘
```

- **`flake.nix`** — which tools each environment contains.
- **`flake.lock`** — the exact nixpkgs commit those tools come from. This is the "pin".
- **Binaries** come from the official Nix cache, never from this repo.
- **`/nix/store`** keeps local copies. Anything built from the same lock is identical, so it's shared and not downloaded again.

Nix doesn't install tools globally. `nix develop` opens a shell with the tools on `PATH`; leave the shell and they're gone again (but stay cached in `/nix/store`).

Each project gets a tiny `flake.nix` that **points to this repo** instead of defining its own tools. Update the pin here once, and every project can follow.

## Repo layout

```
nix-env/
├── flake.nix               # the dev shells (devShells.*) and templates (templates.*)
├── flake.lock              # the pinned nixpkgs version for everything
├── README.md
└── templates/
    └── quarkus/
        ├── flake.nix       # copied into a project; points back to this repo
        └── .envrc          # "use flake" — lets direnv load the shell automatically
```

What a project receives from the template:

```nix
{
  inputs.envs.url = "github:RashidIsmayilzada/nix-env";

  outputs = { envs, ... }: {
    devShells.x86_64-linux.default = envs.devShells.x86_64-linux.quarkus;
  };
}
```

## Computer vision on AMD GPUs (`cv-rocm`)

```bash
nixinit cv-rocm                     # in a project folder
python -c 'import torch; print(torch.cuda.is_available(), torch.cuda.get_device_name(0))'
```

- PyTorch is the ROCm build from cache.nixos.org (no source build). torchvision and EasyOCR are rebuilt against it locally once (a few minutes).
- ROCm runs on GPUs ROCm supports (RDNA2/3/4 and Instinct; tested on RX 9070 XT, gfx1201). The host only needs the `amdgpu` kernel driver; no ROCm install.
- ROCm PyTorch shows the GPU as `cuda` – use `device="cuda"` as usual.
- `HIP_VISIBLE_DEVICES` defaults to `0` so an integrated AMD GPU isn't picked by mistake.
- First download is large (~6.5 GiB).

## Prerequisites

1. **Nix with flakes enabled.** Check with:
   ```bash
   nix config show experimental-features   # should include: flakes nix-command
   ```
2. **git** — flakes inside a git repo only see files git tracks.
3. **Optional: direnv + nix-direnv** — loads the environment automatically on `cd` and protects it from garbage collection:
   ```bash
   nix profile install nixpkgs#direnv nixpkgs#nix-direnv
   echo 'direnv hook fish | source' >> ~/.config/fish/config.fish
   mkdir -p ~/.config/direnv
   echo 'source $HOME/.nix-profile/share/nix-direnv/direnvrc' > ~/.config/direnv/direnvrc
   ```
4. **Optional: Docker or Podman** — Quarkus Dev Services uses it to start databases (e.g. Postgres) automatically. On Arch/CachyOS install it with pacman, not Nix:
   ```bash
   sudo pacman -S podman
   systemctl --user enable --now podman.socket
   set -Ux DOCKER_HOST unix://$XDG_RUNTIME_DIR/podman/podman.sock
   ```

## Quick start

```bash
# See what's in this repo
nix flake show github:RashidIsmayilzada/nix-env

# Use an environment once, without adding any files
nix develop github:RashidIsmayilzada/nix-env#quarkus

# Add an environment to a project folder
cd my-project
nix flake init -t github:RashidIsmayilzada/nix-env#quarkus
git add flake.nix .envrc
nix develop            # or: direnv allow
```

## The `nixinit` shortcut

A fish function that replaces the long `nix flake init -t …` line. Save it as `~/.config/fish/functions/nixinit.fish`:

```fish
function nixinit --description 'Add a dev environment from github:RashidIsmayilzada/nix-env to this folder'
    set -l repo github:RashidIsmayilzada/nix-env
    set -l template quarkus
    if set -q argv[1]
        set template $argv[1]
    end

    if test "$template" = list
        nix flake show $repo
        return
    end

    nix flake init -t $repo#$template; or return

    # Every environment gets direnv, even if its template has no .envrc
    if not test -e .envrc
        echo 'use flake' > .envrc
    end

    if not git rev-parse --is-inside-work-tree &>/dev/null
        git init -q
        echo "Initialized git repo"
    end
    git add flake.nix .envrc 2>/dev/null

    if type -q direnv
        direnv allow
    else
        echo "Run 'nix develop' to enter the environment"
    end
end
```

Usage:

```fish
nixinit            # add the quarkus environment to the current folder
nixinit quarkus    # same, explicit
nixinit list       # show available environments
```

It adds `flake.nix` + `.envrc`, runs `git init` if needed, stages both files, and runs `direnv allow` if direnv is installed.

## Starting a new Quarkus project

`quarkus create app` **creates the project folder itself** (named after the artifact id), so run it from the parent folder — don't create the folder first.

```bash
cd ~/Projects

# 1. Generate the project using this repo's tools (nothing installed globally)
nix develop github:RashidIsmayilzada/nix-env#quarkus -c \
  quarkus create app com.example:my-app \
  --extension='rest-jackson,hibernate-orm-panache,jdbc-postgresql,hibernate-validator,scheduler,rest-client-jackson,smallrye-openapi,smallrye-health'

# 2. Give the project its environment
cd my-app
nixinit

# 3. Run it
nix develop            # skip if direnv loaded it already
quarkus dev
```

Useful extensions for a typical REST backend:

| Extension | Use |
|---|---|
| `rest-jackson` | REST endpoints with JSON |
| `hibernate-orm-panache` + `jdbc-postgresql` | Database entities with simple queries |
| `hibernate-validator` | Request validation (`@NotBlank`, `@Positive`, …) |
| `scheduler` | Scheduled jobs (`@Scheduled(cron = "...")`) |
| `rest-client-jackson` | Calling external APIs |
| `smallrye-openapi` | Swagger UI at `/q/swagger-ui` |
| `smallrye-health` | Health checks at `/q/health` |

Add more later with `quarkus ext add <name>`.

In `quarkus dev`: press `d` for the Dev UI, `w` to open the app, `r` to run tests. Code reloads on save.

## Daily workflow

```bash
cd ~/Projects/my-app
nix develop        # or automatic with direnv
quarkus dev
```

## Updating tool versions

Nothing changes until you decide to update.

```bash
# 1. In this repo: move the pin to the newest nixpkgs
cd ~/Projects/nix-envs
nix flake update
nix develop .#quarkus -c java -version     # quick check
git commit -am "Update nixpkgs" && git push

# 2. In each project, when you're ready for the new versions
nix flake update envs
```

Updating downloads the new tool versions once; after that every updated project shares them.

## Adding a new environment

1. Add a shell in `flake.nix` under `devShells.${system}`:
   ```nix
   node = pkgs.mkShell {
     packages = with pkgs; [ nodejs_22 pnpm ];
   };
   ```
2. Optionally add a template: copy `templates/quarkus/` to `templates/node/`, change `.quarkus` to `.node` in its `flake.nix`, and register it:
   ```nix
   templates.node = {
     path = ./templates/node;
     description = "Node.js project shell";
   };
   ```
3. Test, commit, push:
   ```bash
   git add . && nix flake show && nix develop .#node
   git commit -m "Add node environment" && git push
   ```
4. Use it: `nixinit node`.

Find package names at <https://search.nixos.org/packages> or with `nix search nixpkgs <name>`.

## Avoiding re-downloads

Nix only downloads the tools again in two situations:

1. **A different nixpkgs version.** `nixos-unstable` moves every few days. A project with its *own* nixpkgs input locks whatever is newest that day → different packages → new download. **Fix:** use the template (projects point to this repo, so they all share its pin). Copy `flake.nix` *and* `flake.lock` together if you ever copy a flake by hand.
2. **Garbage collection.** A plain `nix develop` doesn't mark its packages as in use, so `nix-collect-garbage` deletes them. **Fix:** use nix-direnv (it keeps them protected automatically), or protect a project manually:
   ```bash
   nix develop --profile .nix-dev-profile    # add .nix-dev-profile* to .gitignore
   ```

Cleaning up old versions:

```bash
nix-collect-garbage            # deletes unused store paths
nix-collect-garbage --dry-run  # preview first
```

Avoid `nix-collect-garbage -d` unless you mean it — it also deletes old profile generations (no rollback).

## Editor (Zed)

On Arch the Zed command is `zeditor` (`alias --save zed zeditor` to get `zed`).

Start it **from inside the environment** so Java tooling finds the JDK:

```bash
nix develop -c zeditor .
```

With direnv set up, a plain `zeditor .` inside the project folder is enough. Launching Zed from the app menu won't see the Nix JDK.

## Troubleshooting

**`does not provide attribute 'apps.x86_64-linux.default' … or 'packages.x86_64-linux.default'`**
You ran `nix run` / `nix build` / `nix shell`. These environments are dev shells — use `nix develop`.

| Command | Uses from the flake | For |
|---|---|---|
| `nix develop` | `devShells.<system>.default` | a shell with dev tools ← **this one** |
| `nix run` | `apps…` / `packages….default` | running a program the flake builds |
| `nix build` | `packages….default` | building an output (jar, container, …) |
| `nix shell nixpkgs#foo` | a nixpkgs package | temporary one-off tools |

**`path '…/flake.nix' does not exist` / changes are ignored**
The folder is a git repo and the file isn't tracked. Run `git add flake.nix .envrc` (no commit needed).

**`warning: creating lock file …`**
Not an error — Nix pinned the inputs. Commit `flake.lock`.

**`warning: Git tree … is dirty`**
Harmless — there are uncommitted changes.

**Everything is downloading again**
See [Avoiding re-downloads](#avoiding-re-downloads). Compare pins with:
```bash
jq -r '.nodes.nixpkgs.locked.rev' flake.lock
```

**Quarkus Dev Services can't start Postgres**
Docker/Podman isn't running or `DOCKER_HOST` isn't set — see [Prerequisites](#prerequisites).

**`quarkus create app` makes a nested folder / refuses**
Run it from the parent folder; it creates the project folder itself and won't write into an existing non-empty one.

## Cheat sheet

| Task | Command |
|---|---|
| List environments | `nixinit list` |
| Add environment to a project | `nixinit` / `nixinit <name>` |
| One-off shell | `nix develop github:RashidIsmayilzada/nix-env#quarkus` |
| Enter project shell | `nix develop` |
| Run a command in the shell | `nix develop -c <cmd>` |
| New Quarkus app | `nix develop github:RashidIsmayilzada/nix-env#quarkus -c quarkus create app com.example:my-app` |
| Start Quarkus | `quarkus dev` |
| Update pin (this repo) | `nix flake update` → commit → push |
| Follow update (project) | `nix flake update envs` |
| Clean up the store | `nix-collect-garbage` |
