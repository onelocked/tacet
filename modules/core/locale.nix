{
  exo.core =
    { lib, ... }:
    {
      time.timeZone = lib.mkDefault "Europe/London";
      i18n.defaultLocale = lib.mkDefault "en_GB.UTF-8";
      i18n.extraLocaleSettings = lib.mkDefault (
        [
          "LC_ADDRESS"
          "LC_IDENTIFICATION"
          "LC_MEASUREMENT"
          "LC_MONETARY"
          "LC_NAME"
          "LC_NUMERIC"
          "LC_PAPER"
          "LC_TELEPHONE"
          "LC_TIME"
        ]
        |> map (locale: lib.nameValuePair locale "en_GB.UTF-8")
        |> builtins.listToAttrs
      );

      perUser.pipi = {
        time.timeZone = "Europe/Moscow";
        i18n.defaultLocale = "ru_RU.UTF-8";
        i18n.extraLocaleSettings =
          [
            "LC_ADDRESS"
            "LC_IDENTIFICATION"
            "LC_MEASUREMENT"
            "LC_MONETARY"
            "LC_NAME"
            "LC_NUMERIC"
            "LC_PAPER"
            "LC_TELEPHONE"
            "LC_TIME"
          ]
          |> map (locale: lib.nameValuePair locale "ru_RU.UTF-8")
          |> builtins.listToAttrs;
      };
    };
}
