{
  exo.mods.desktop =
    { lib, config, ... }:
    let
      cfg = config.forte.gpu-screen-recorder;
    in
    {
      config = lib.mkIf cfg.enable {
        programs.gpu-screen-recorder = {
          enable = true;
          ui.enable = true;
        };
        hj.systemd.services = {
          gsr-ui = {
            enableDefaultPath = false;
            description = "gpu screen recorder ui";
            after = [ "graphical-session.target" ];
            wantedBy = [ "graphical-session.target" ];
            serviceConfig = {
              Type = "simple";
              ExecStart = "${lib.getExe config.programs.gpu-screen-recorder.ui.package}";
            };
          };
        };
      };
      options.forte.gpu-screen-recorder.enable = lib.mkEnableOption "GPU Screen Recorder";
    };
}
