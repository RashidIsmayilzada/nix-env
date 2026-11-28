{
  description = "Reusable dev environments and project templates";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
    in {
      # Dev shells: `nix develop github:RashidIsmayilzada/nix-env#<name>`
      devShells.${system} = {
        quarkus = pkgs.mkShell {
          packages = with pkgs; [ jdk21 maven quarkus ];
          shellHook = ''
            export JAVA_HOME=${pkgs.jdk21}
            echo "Quarkus dev shell ready (JDK $(java -version 2>&1 | head -1 | cut -d'"' -f2))"
          '';
        };
      };

      # Templates: `nix flake init -t github:RashidIsmayilzada/nix-env#<name>`
      templates = {
        quarkus = {
          path = ./templates/quarkus;
          description = "Quarkus project shell (JDK 21, Maven, Quarkus CLI)";
          welcomeText = ''
            Quarkus environment added. Next:
              git add flake.nix .envrc
              direnv allow      # or: nix develop
          '';
        };
      };
    };
}
