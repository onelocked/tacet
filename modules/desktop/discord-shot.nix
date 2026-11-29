{
  exo.mods.desktop =
    {
      pkgs,
      lib,
      config,
      constants,
      self',
      ...
    }:
    let
      discordshot = pkgs.writeShellApplication {
        name = "discordshot";
        runtimeInputs = with pkgs; [
          coreutils
          curl
          grim
          jq
          libnotify
          slurp
          wl-clipboard
        ];
        text = # bash
          ''
            WEBHOOK_FILE="''${DISCORD_WEBHOOK_FILE:-${config.sops.secrets."pipi/discord-webhook".path}}"
            AVATAR_URL="https://i.pinimg.com/originals/f3/0d/86/f30d86c46fc41d8f3b837d2ea067399d.png"
            FOOTER_TEXT="pipi отправила скришотик"
            FOOTER_ICON="https://i.pinimg.com/originals/f3/0d/86/f30d86c46fc41d8f3b837d2ea067399d.png"
            USERNAME="Pipishots 🌸"
            EMBED_COLOR=$((16#FF69B4))

            CAPTIONS=(
              "⊹₊˚‧︵‿₊୨ᰔ୧₊‿︵‧˚₊⊹"
            )
            # -----------------------------------------------------------------------------

            if [[ ! -r "$WEBHOOK_FILE" ]]; then
              echo "Can't read webhook file: $WEBHOOK_FILE" >&2
              notify-send -u critical "Screenshot failed" "Can't read $WEBHOOK_FILE"
              exit 1
            fi
            WEBHOOK_URL="$(tr -d '[:space:]' <"$WEBHOOK_FILE")"

            FILENAME="screenshot_$(date +%Y%m%d_%H%M%S).png"
            TMPFILE="$(mktemp --suffix=.png)"
            trap 'rm -f "$TMPFILE"' EXIT

            # Pick an area
            GEOMETRY="$(slurp)" || exit 0
            grim -g "$GEOMETRY" "$TMPFILE"

            # Also copy to clipboard
            wl-copy <"$TMPFILE"

            DESC="''${CAPTIONS[RANDOM % ''${#CAPTIONS[@]}]}"

            PAYLOAD="$(jq -n \
              --arg img "attachment://$FILENAME" \
              --arg desc "$DESC" \
              --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
              --arg avatar "$AVATAR_URL" \
              --arg text "$FOOTER_TEXT" \
              --arg icon "$FOOTER_ICON" \
              --arg username "$USERNAME" \
              --argjson color "$EMBED_COLOR" \
              '{
                username: $username,
                avatar_url: $avatar,
                content: "",
                embeds: [{
                  description: $desc,
                  image: { url: $img },
                  color: $color,
                  timestamp: $ts,
                  footer: { text: $text, icon_url: $icon }
                }]
              }')"

            RESPONSE="$(curl -sS -X POST "$WEBHOOK_URL?wait=true" \
              -F "payload_json=$PAYLOAD" \
              -F "files[0]=@$TMPFILE;filename=$FILENAME")"

            if echo "$RESPONSE" | jq -e '.id' >/dev/null 2>&1; then
              notify-send "Screenshot sent" "Posted to Discord 💖"
            else
              echo "Discord error: $RESPONSE" >&2
              notify-send -u critical "Screenshot failed" "$RESPONSE"
              exit 1
            fi
          '';
      };
    in
    {
      sops.secrets."pipi/discord-webhook".owner = constants.username;
      perUser.pipi = {
        forte.hyprland.lua.keybinds = # lua
          ''
            hl.bind("Print", hl.dsp.exec_raw("${lib.getExe self'.packages.vpnrun} ${lib.getExe discordshot}"))
          '';
      };
    };
}
