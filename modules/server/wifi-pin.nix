_: {
  flake.modules.nixos.serverWifiPin =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      options.homelab.wifiPin = lib.mkOption {
        type = lib.types.attrsOf lib.types.str;
        default = { };
      };

      config.systemd.services = lib.mapAttrs' (
        interface: bssid:
        lib.nameValuePair "wifi-pin-${interface}" {
          wantedBy = [ "multi-user.target" ];
          path = [
            pkgs.gawk
            pkgs.iw
          ];
          serviceConfig = {
            Restart = "always";
            RestartSec = 30;
          };
          script = ''
            iface=${interface}
            want=${lib.toLower bssid}

            hold=180
            floor=-75
            bus=fi.w1.wpa_supplicant1

            pinned=
            since=0
            sighted=
            misses=0
            freq=
            swept=-900

            link() {
              iw dev "$iface" link | awk '
                $1 == "Connected" { bssid = $3 }
                $1 == "freq:" { freq = int($2) }
                END { print bssid, freq }
              '
            }

            sighting() {
              iw dev "$iface" scan dump | awk -v want="$want" '
                $1 == "BSS" { on = substr($2, 1, 17) == want }
                on && $1 == "freq:" { freq = int($2) }
                on && $1 == "signal:" { signal = int($2) }
                on && $1 == "last" && $4 == "ms" && $3 < 30000 { fresh = 1 }
                END { if (fresh) print freq, signal }
              '
            }

            network() {
              wpa=$(busctl --system call "$bus" /fi/w1/wpa_supplicant1 "$bus" GetInterface s "$iface" 2> /dev/null | awk '{ print $2 }' | tr -d '"')
              [ -n "$wpa" ] || return 1

              net=$(busctl --system get-property "$bus" "$wpa" "$bus.Interface" CurrentNetwork 2> /dev/null | awk '{ print $2 }' | tr -d '"')
              [ -n "$net" ] && [ "$net" != / ]
            }

            props() { # a profile lock blocks failover
              busctl --system set-property "$bus" "$net" "$bus.Network" Properties 'a{sv}' 2 bssid s "$1" bgscan s "$2"
            }

            backoff() { # a flapping ap bounces the link
              hold=$((hold * 2))
              [ "$hold" -le 3600 ] || hold=3600
            }

            move() {
              local bgscan cur

              network || return 1
              bgscan=$(busctl --system get-property "$bus" "$net" "$bus.Network" Properties | sed -n 's/.*"bgscan" s "\\"\([^\\]*\)\\"".*/\1/p')
              props "$want" "" || return 1

              if busctl --system call "$bus" "$wpa" "$bus.Interface" Roam s "$want" > /dev/null; then
                for _ in 1 2 3 4 5 6 7 8 9 10 11 12; do # networkmanager drops the link after 15 s
                  sleep 1
                  read -r cur _ <<< "$(link)"
                  [ "$cur" != "$want" ] || return 0
                done
              fi

              props any "$bgscan" || true
              read -r cur _ <<< "$(link)"
              [ -n "$cur" ] || busctl --system call "$bus" "$wpa" "$bus.Interface" Reassociate > /dev/null || true
              return 1
            }

            step() {
              local cur at signal

              read -r cur at <<< "$(link)"

              if [ "$cur" = "$want" ]; then
                freq=$at
                sighted=

                if network && [ "$net" != "$pinned" ] && props "$want" ""; then
                  pinned=$net
                  since=$SECONDS
                  echo "holding the pinned ap on $freq MHz"
                fi

                return 0
              fi

              if [ -n "$pinned" ]; then
                pinned=
                backoff
                [ $((SECONDS - since)) -lt 600 ] || hold=180
                echo "lost the pinned ap, moving back needs $hold s in sight"
              fi

              if [ -z "$cur" ]; then
                sighted=
                return 0
              fi

              if [ -n "$freq" ]; then
                iw dev "$iface" scan freq "$freq" > /dev/null 2>&1 || true
              elif [ $((SECONDS - swept)) -ge 900 ]; then
                swept=$SECONDS
                iw dev "$iface" scan > /dev/null 2>&1 || true
              fi

              read -r at signal <<< "$(sighting)"

              if [ -z "$at" ] || [ "$signal" -lt "$floor" ]; then
                misses=$((misses + 1))
                [ "$misses" -lt 2 ] || sighted=
                [ "$misses" -lt 10 ] || freq=
                return 0
              fi

              freq=$at
              misses=0
              [ -n "$sighted" ] || sighted=$SECONDS
              [ $((SECONDS - sighted)) -ge "$hold" ] || return 0

              sighted=

              if move; then
                pinned=$net
                since=$SECONDS
                echo "moved back to the pinned ap on $freq MHz"
                return 0
              fi

              backoff
              echo "could not move back, trying again after $hold s in sight"
            }

            while :; do
              step
              sleep 30
            done
          '';
        }
      ) config.homelab.wifiPin;
    };
}
