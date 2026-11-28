# nix-env

My reusable Nix dev environments. One pinned nixpkgs (`flake.lock`) for every project, so tools are only downloaded once.

## Environments

| Name | Tools |
|---|---|
| `quarkus` | JDK 21, Maven, Quarkus CLI |

## Use

```bash
# One-off shell, no files added
nix develop github:RashidIsmayilzada/nix-env#quarkus

# Add the environment to a project
cd my-project
nix flake init -t github:RashidIsmayilzada/nix-env#quarkus
git add flake.nix .envrc
direnv allow            # or: nix develop
```

## Update tool versions

```bash
# here
nix flake update && git commit -am "Update nixpkgs" && git push

# then in each project, when ready
nix flake update envs
```

## Add an environment

Add a shell under `devShells.${system}` in `flake.nix`, and optionally a template in `templates/<name>/` plus a `templates.<name>` entry.
