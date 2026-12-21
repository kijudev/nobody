{
  description = "Nobody: Odin + SDL3 + Python";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs =
    { self, nixpkgs }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      devShells = forAllSystems (
        pkgs:
        let
          runtimeLibs = with pkgs; [
            sdl3
            raylib
            vulkan-loader
            libGL
            wayland
            libxkbcommon
            libx11
            libxcursor
            libxrandr
            libxi
          ];
          python = pkgs.python3.withPackages (ps: [
            ps.requests
            ps.rich
            ps.debugpy
          ]);
        in
        {
          default = pkgs.mkShell {
            packages =
              with pkgs;
              [
                odin
                ols
                just
                clang
                shader-slang
                sdl3
                raylib
                vulkan-tools
                vulkan-validation-layers

                uv
                ruff
                basedpyright
              ]
              ++ [ python ];

            LD_LIBRARY_PATH = pkgs.lib.makeLibraryPath runtimeLibs;
            LIBRARY_PATH = pkgs.lib.makeLibraryPath [
              pkgs.sdl3
              pkgs.raylib
            ];
            VK_LAYER_PATH = "${pkgs.vulkan-validation-layers}/share/vulkan/explicit_layer.d";
          };
        }
      );
    };
}
