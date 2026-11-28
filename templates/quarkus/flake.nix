{
  description = "Project dev shell, provided by nix-env";

  inputs.envs.url = "github:RashidIsmayilzada/nix-env";

  outputs = { envs, ... }: {
    devShells.x86_64-linux.default = envs.devShells.x86_64-linux.quarkus;
  };
}
