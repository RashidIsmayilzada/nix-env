{
  description = "Reusable dev environments and project templates";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};

      # Python where every package uses the ROCm (AMD GPU) build of PyTorch.
      # torch itself comes prebuilt from cache.nixos.org; only torchvision and
      # easyocr are rebuilt against it (CPU-side C++, a few minutes, once).
      pythonRocm = pkgs.python3.override {
        self = pythonRocm;
        packageOverrides = final: prev: {
          torch = prev.torch.override {
            triton = final.triton-no-cuda;
            rocmSupport = true;
            cudaSupport = false;
          };
        };
      };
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

        # Computer vision on AMD GPUs: PyTorch (ROCm) + OCR + PDF/DOCX tooling
        cv-rocm = pkgs.mkShell {
          packages = [
            (pythonRocm.withPackages (ps: with ps; [
              torch
              torchvision
              easyocr
              opencv4
              numpy
              pillow
              pypdfium2   # PDF -> images
              python-docx # write .docx
              reportlab   # write .pdf
              tqdm
              rapidfuzz   # fast edit distance (OCR accuracy)
            ]))
            pkgs.rocmPackages.rocminfo
            pkgs.rocmPackages.rocm-smi
            pkgs.dejavu_fonts
          ];
          shellHook = ''
            # Only use the discrete GPU; integrated AMD GPUs aren't supported by ROCm
            # and can break device selection. Override per machine if needed.
            export HIP_VISIBLE_DEVICES=''${HIP_VISIBLE_DEVICES:-0}
            export DEJAVU_FONT_DIR=${pkgs.dejavu_fonts}/share/fonts/truetype
            echo "cv-rocm shell ready: $(python -c 'import torch; print("torch", torch.__version__, "| HIP", torch.version.hip, "| GPU:", torch.cuda.get_device_name(0) if torch.cuda.is_available() else "none")' 2>/dev/null)"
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
        cv-rocm = {
          path = ./templates/cv-rocm;
          description = "Computer vision on AMD GPUs (PyTorch ROCm, EasyOCR, OpenCV, PDF/DOCX)";
          welcomeText = ''
            cv-rocm environment added. Next:
              git add flake.nix .envrc .gitignore
              direnv allow      # or: nix develop
              python -c 'import torch; print(torch.cuda.is_available())'
          '';
        };
      };
    };
}
