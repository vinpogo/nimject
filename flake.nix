{
  description = "Tasks for coding agents, kept as Markdown files in the repository";

  inputs = {
    # Older branches lack nim >= 2.2.12.
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    nimver = {
      url = "github:vinpogo/nimver";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Must name the commits nimble.lock pins; the *-matches-nimble-lock checks enforce it.
    nim-results = {
      url = "github:arnetheduck/nim-results/df8113dda4c2d74d460a8fa98252b0b771bf1f27";
      flake = false;
    };
    nim-yaml = {
      url = "github:flyx/NimYAML/204e95cd521eaaed8535d36742023d65938244a0";
      flake = false;
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      nimver,
      nim-results,
      nim-yaml,
    }:
    let
      inherit (nixpkgs) lib;

      # x86_64-darwin is gone from nixos-unstable.
      forAllSystems = lib.genAttrs [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];

      maybeVersion = builtins.match ".*\n[[:space:]]*version[[:space:]]*=[[:space:]]*\"([^\"]+)\".*" (
        builtins.readFile ./nimject.nimble
      );
      version =
        if maybeVersion == null then
          throw "flake.nix: no `version = \"...\"` line found in nimject.nimble"
        else
          builtins.head maybeVersion;

      src = lib.fileset.toSource {
        root = ./.;
        fileset = lib.fileset.unions [
          ./nimject.nimble
          ./config.nims
          (lib.fileset.fileFilter (file: file.hasExt "nim") ./src)
          (lib.fileset.fileFilter (file: file.hasExt "nim") ./tests)
          ./tests/fixtures
          # tests/test_plugin.nim checks the Claude Code plugin against the binary
          # and its version against package.json.
          ./package.json
          ./plugin
          ./.claude-plugin
        ];
      };

      nimject =
        pkgs:
        pkgs.buildNimPackage (finalAttrs: {
          pname = "nimject";
          inherit version src;

          nimDefines = [ "NimblePkgVersion=${finalAttrs.version}" ];
          nimFlags = [
            "--path:src"
            "--path:${nim-results}"
            "--path:${nim-yaml}"
            "--opt:speed"
          ];

          nativeBuildInputs = [ pkgs.makeWrapper ];

          # Every consumer builds from source, and the suites need not run for them; `checks` runs them.
          doCheck = false;
          nativeCheckInputs = [
            pkgs.gitMinimal
            pkgs.writableTmpDirAsHomeHook
          ];

          # The end-to-end suites run the binary at the source root (tests/support.nim).
          preCheck = ''
            ln -s $out/bin/nimject nimject
          '';

          postInstall = ''
            wrapProgram $out/bin/nimject --suffix PATH : ${lib.makeBinPath [ pkgs.gitMinimal ]}
          '';

          meta = {
            description = "Tasks for coding agents, kept as Markdown files in the repository";
            homepage = "https://github.com/vinpogo/nimject";
            license = lib.licenses.gpl3Plus;
            mainProgram = "nimject";
          };
        });

      locked = (lib.importJSON ./nimble.lock).packages;

      matchesLock =
        pkgs: name: input:
        if input.rev == locked.${name}.vcsRevision then
          pkgs.runCommand "${name}-matches-nimble-lock" { } "touch $out"
        else
          throw "flake.nix pins ${name} at ${input.rev}, but nimble.lock pins ${locked.${name}.vcsRevision}: update the input and run `nix flake lock`";
    in
    {
      packages = forAllSystems (
        system:
        let
          package = nimject nixpkgs.legacyPackages.${system};
        in
        {
          nimject = package;
          default = package;
        }
      );

      overlays.default = final: _: { nimject = nimject final; };

      devShells = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          default = pkgs.mkShell {
            packages = [
              pkgs.nim
              pkgs.nimble
              pkgs.nph
              pkgs.git
              pkgs.just
              nimver.packages.${system}.default
              # `just lint-workflows`; actionlint runs shellcheck on `run:` scripts
              pkgs.actionlint
              pkgs.shellcheck
            ];
          };
        }
      );

      formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixfmt);

      checks = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          nimject = self.packages.${system}.nimject.overrideAttrs { doCheck = true; };
          results-matches-nimble-lock = matchesLock pkgs "results" nim-results;
          yaml-matches-nimble-lock = matchesLock pkgs "yaml" nim-yaml;
        }
      );
    };
}
