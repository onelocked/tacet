{
  exo.mods.agents = { pkgs, ... }: {
    hj.packages = with pkgs; [
      omp
      pi-coding-agent
      python3
      libnotify
    ];
    forte.persist.home.directories = [
      ".config/opencode"
      ".local/share/opencode"
      ".local/state/opencode"
      ".cache/opencode"
      ".omp"
      ".pi"
    ];
  };
}
