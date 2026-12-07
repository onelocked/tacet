{
  exo.mods.dev =
    { pkgs, ... }:
    {
      programs.git = {
        enable = true;
        config = {
          user = {
            name = "onelocked";
            email = "git@onelock.org";
          };
          interactive = {
            diffFilter = "delta --color-only";
          };
          core = {
            editor = "$EDITOR";
            pager = "delta";
            excludesfile = "${pkgs.writeText "gitignore-global" ''
              .envrc
              .direnv
              result*
            ''}";
          };
          delta = {
            navigate = true;
            light = true;
            line-numbers = true;
            hyperlinks = true;
          };
          merge = {
            conflictStyle = "zdiff3";
          };
          diff = {
            colorMoved = "default";
            algorithm = "histogram";
          };
          pager = {
            diff = "hunk pager --mode=split";
            show = "hunk pager --mode=split";
            log = "hunk pager --mode=split";
          };
          init.defaultBranch = "main";
          advice.objectNameWarning = false;
          pull.rebase = true;
          safe.directory = "/tmp";
        };
      };
    };
}
