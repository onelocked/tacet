{
  tack.inputs.moonlight-qt = {
    url = "gh:moonlight-stream/moonlight-qt";
    type = "fetch";
    submodules = true;
    group = "desktop";
  };
  exo.mods.media = { self', ... }: {
    programs.moonlight-qt = {
      enable = true;
      package = self'.packages.moonlight-qt;
      capSysNice = true;
    };
    perUser.onelock = {
      forte.hyprland.lua.window-rules = # lua
        ''
          hl.window_rule({
            name            = "Moonlight",
            match           = { class = "com.moonlight_stream.Moonlight", title = "onelock - Moonlight" },
            fullscreen      = false,
            scrolling_width = 0.95,
            content         = "game",
            workspace       = "5 silent",
            immediate       = true,
            no_shadow       = false,
            opacity         = "1 override",
            no_auto_hdr     = true,
          })
          hl.window_rule({
            name             = "Moonlight-window",
            match            = { class = "com.moonlight_stream.Moonlight", title = "negative:onelock - Moonlight" },
            fullscreen       = false,
            no_initial_focus = true,
            suppress_event   = "fullscreen maximize activate activatefocus",
            workspace       = "5 silent",
            decorate         = false,
            opacity          = "1 override",
          })
        '';
    };
    perUser.pipi = {
      forte.xdg.desktopEntries = {
        "firekeeper" = {
          name = "firekeeper";
          genericName = "Moonlight stream";
          comment = "Start streaming gaming-pc";
          exec = "app2unit moonlight stream firekeeper nix";
          type = "Application";
          icon = "moonlight";
          startupNotify = false;
        };
        "lucatiel" = {
          name = "firekeeper";
          genericName = "Moonlight stream";
          comment = "Start streaming gaming-pc";
          exec = "app2unit moonlight stream lucatiel desktop";
          type = "Application";
          icon = "moonlight";
          startupNotify = false;
        };
      };
      hj.systemd.services.moonpost = {
        enableDefaultPath = false;
        description = "moonshine - HTTP trigger for Moonlight streams";
        after = [ "graphical-session.target" ];
        wantedBy = [ "graphical-session.target" ];
        serviceConfig = {
          ExecStart = "${self'.packages.vpnrun}/bin/vpnrun ${self'.packages.moonpost}/bin/moonpost";
          Restart = "on-failure";
          RestartSec = 5;
        };
      };
      forte.hyprland.lua.window-rules = # lua
        ''
          hl.window_rule({
            name            = "Moonlight-no-activate",
            match           = { class = "com.moonlight_stream.Moonlight", title = "Moonlight"},
            fullscreen      = false,
            suppress_event   = "fullscreen maximize activate activatefocus",
            workspace       = "4 silent",
            no_auto_hdr     = true,
          })

          local CLASS  = "com.moonlight_stream.Moonlight"
          local TITLES = { "firekeeper - Moonlight", "lucatiel - Moonlight" }

          local normal, gaming = {}, {}

          for i, title in ipairs(TITLES) do
            normal[i] = hl.window_rule({
              name = "Moonlight-" .. i,
              match = { class = CLASS, title = title },
              fullscreen = false,
              scrolling_width = 0.95,
              no_initial_focus = true,
              content = "game",
              opacity = "1 override",
              no_auto_hdr = true,
            })

            gaming[i] = hl.window_rule({
              name = "Moonlight-" .. i .. "-gaming",
              match = { class = CLASS, title = title },
              fullscreen = false,
              scrolling_width = 0.5,
              workspace = "6 silent",
              no_initial_focus = true,
              content = "game",
              opacity = "1 override",
              no_auto_hdr = true,
            })
            gaming[i]:set_enabled(false)
          end

          local function hasTag(w, tag)
            local tags = w and w.tags
            if not tags then return false end
            for _, t in ipairs(tags) do
              if (t:gsub("%*$", "")) == tag then return true end
            end
            return false
          end

          local gameFocused = false

          local function syncGameFocus(w)
            local now = hasTag(w, "proton-game")
            if now == gameFocused then return end
            gameFocused = now
            for _, r in ipairs(normal) do r:set_enabled(not now) end
            for _, r in ipairs(gaming) do r:set_enabled(now) end
          end

          hl.on("window.active", syncGameFocus)
          hl.on("window.update_rules", function(w)
            if w and w.active then syncGameFocus(w) end
          end)
          hl.on("config.reloaded", function() syncGameFocus(hl.get_active_window()) end)
        '';
    };
  };
  perSystem =
    {
      pkgs,
      inputs,
      ...
    }:
    {
      remotePackages.moonlight-qt = pkgs.stdenv.mkDerivation {
        pname = "moonlight-qt";
        version = inputs._meta.moonlight-qt.rev;
        src = inputs.moonlight-qt;
        nativeBuildInputs = with pkgs; [
          qt6.qmake
          qt6.wrapQtAppsHook
          pkg-config
          vulkan-headers
        ];
        buildInputs = with pkgs; [
          SDL2
          SDL2_ttf
          ffmpeg
          libopus
          libplacebo
          qt6.qtdeclarative
          qt6.qtsvg
          openssl
          alsa-lib
          libpulseaudio
          libva
          libvdpau
          libxkbcommon
          qt6.qtwayland
          wayland
          libdrm
        ];
        qmakeFlags = [ "CONFIG+=disable-prebuilts" ];
        meta.mainProgram = "moonlight";
      };
      packages.moonpost = pkgs.stdenv.mkDerivation {
        pname = "moonpost";
        version = "0.1";
        dontUnpack = true;
        nativeBuildInputs = [ pkgs.rustc ];
        buildPhase = ''
          runHook preBuild
          rustc --edition 2024 -O $src -o moonpost
          runHook postBuild
        '';
        installPhase = ''
          install -Dm755 moonpost $out/bin/moonpost
        '';
        src =
          pkgs.writeText "main.rs" # rust
            ''
              //!   curl -X POST http://10.8.0.3:6969 -d firekeeper
              //!   curl -X POST http://10.8.0.3:6969 -d lucatiel

              use std::io::{Read, Write};
              use std::net::{TcpListener, TcpStream};
              use std::process::{Child, Command};
              use std::sync::Mutex;
              use std::thread;
              use std::time::Duration;

              const ADDR: &str = "10.8.0.3:6969";
              const MAX_REQUEST: usize = 8 * 1024;
              const READ_TIMEOUT: Duration = Duration::from_secs(5);

              static RUNNING: Mutex<Option<Child>> = Mutex::new(None);

              fn target(body: &str) -> Option<&'static [&'static str]> {
                  match body.trim() {
                      "firekeeper" => Some(&["moonlight", "stream", "firekeeper", "nix"]),
                      "lucatiel" => Some(&["moonlight", "stream", "lucatiel", "desktop"]),
                      _ => None,
                  }
              }

              fn respond(stream: &mut TcpStream, status: &str, body: &str) {
                  let _ = write!(
                      stream,
                      "HTTP/1.1 {status}\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{body}",
                      body.len()
                  );
              }

              fn find(haystack: &[u8], needle: &[u8]) -> Option<usize> {
                  haystack.windows(needle.len()).position(|w| w == needle)
              }

              fn handle(mut stream: TcpStream) {
                  let _ = stream.set_read_timeout(Some(READ_TIMEOUT));

                  let mut buf = Vec::with_capacity(1024);
                  let mut chunk = [0u8; 1024];
                  let head_end = loop {
                      match stream.read(&mut chunk) {
                          Ok(0) | Err(_) => return,
                          Ok(n) => buf.extend_from_slice(&chunk[..n]),
                      }
                      if let Some(i) = find(&buf, b"\r\n\r\n") {
                          break i + 4;
                      }
                      if buf.len() > MAX_REQUEST {
                          respond(&mut stream, "431 Request Header Fields Too Large", "");
                          return;
                      }
                  };

                  let head = String::from_utf8_lossy(&buf[..head_end]);
                  let mut lines = head.lines();
                  let method = lines
                      .next()
                      .and_then(|line| line.split_whitespace().next())
                      .unwrap_or("");
                  if method != "POST" {
                      respond(&mut stream, "405 Method Not Allowed", "POST only\n");
                      return;
                  }

                  let length = lines
                      .take_while(|line| !line.is_empty())
                      .filter_map(|line| line.split_once(':'))
                      .find(|(name, _)| name.eq_ignore_ascii_case("content-length"))
                      .and_then(|(_, value)| value.trim().parse::<usize>().ok())
                      .unwrap_or(0);
                  if length > MAX_REQUEST {
                      respond(&mut stream, "413 Content Too Large", "");
                      return;
                  }

                  while buf.len() < head_end + length {
                      match stream.read(&mut chunk) {
                          Ok(0) | Err(_) => return,
                          Ok(n) => buf.extend_from_slice(&chunk[..n]),
                      }
                  }
                  let body = String::from_utf8_lossy(&buf[head_end..head_end + length]);

                  let Some(args) = target(&body) else {
                      respond(&mut stream, "400 Bad Request", "unknown target\n");
                      return;
                  };

                  let mut running = RUNNING.lock().unwrap_or_else(|e| e.into_inner());
                  if let Some(mut child) = running.take() {
                      let _ = child.kill();
                      let _ = child.wait();
                  }

                  match Command::new(args[0]).args(&args[1..]).spawn() {
                      Ok(child) => {
                          *running = Some(child);
                          respond(&mut stream, "200 OK", "ok\n");
                      }
                      Err(e) => {
                          eprintln!("moonpost: spawn {}: {e}", args.join(" "));
                          respond(&mut stream, "500 Internal Server Error", "launch failed\n");
                      }
                  }
              }

              fn main() {
                  let listener = match TcpListener::bind(ADDR) {
                      Ok(listener) => listener,
                      Err(e) => {
                          eprintln!("moonpost: bind {ADDR}: {e}");
                          std::process::exit(1);
                      }
                  };
                  eprintln!("moonpost: listening on http://{ADDR}");

                  for stream in listener.incoming().flatten() {
                      thread::spawn(move || handle(stream));
                  }
              }
            '';
      };
    };
}
