{
  tack.inputs.nib = {
    url = "gh:manic-systems/nib";
    group = "nitovim";
  };

  neovim.mods =
    { pkgs, self', ... }:
    {
      plugins = {
        nix = {
          enable = true;
          lazyLoad = {
            enable = true;
            settings = {
              ft = [ "nix" ];
            };
          };
        };
        conform-nvim = {
          settings = {
            formatters_by_ft = {
              nix = [ "nixfmt" ];
            };
          };
        };
      };
      lsp.servers.nib = {
        enable = true;
        package = self'.packages.nib;
        config = {
          cmd = [
            "nib"
            "lsp"
          ];
          filetypes = [ "nix" ];
          root_markers = [
            "nib.toml"
            "flake.nix"
            ".git"
          ];
        };
      };
      extraPackages = with pkgs; [ nixfmt-rs ];
    };
}
