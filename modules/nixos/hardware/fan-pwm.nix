{ config, lib, ... }:

let
  cfg = config.my.fanPwm;

  percentToPwm = percent: percent * 255 / 100;

  modeValues = {
    dc = "0";
    pwm = "1";
  };

  mkRule =
    name: fan:
    let
      ch = toString fan.channel;
      pwm = toString (percentToPwm fan.percent);
      modeAttr = lib.optionalString (
        fan.mode != null
      ) '', ATTR{pwm${ch}_mode}="${modeValues.${fan.mode}}"'';
    in
    ''
      # ${name}: ${fan.chip} pwm${ch} @ ${toString fan.percent}% (${pwm}/255)
      ACTION=="add|change", SUBSYSTEM=="hwmon", ATTR{name}=="${fan.chip}", ATTR{pwm${ch}_enable}="1"${modeAttr}, ATTR{pwm${ch}}="${pwm}"
    '';
in
{
  options.my.fanPwm = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule {
        options = {
          chip = lib.mkOption {
            type = lib.types.str;
            description = "hwmon device name (as exposed in /sys/class/hwmon/hwmon*/name).";
          };

          channel = lib.mkOption {
            type = lib.types.ints.positive;
            description = "1-based hwmon PWM channel number (e.g. 3 for pwm3).";
          };

          percent = lib.mkOption {
            type = lib.types.ints.between 0 100;
            description = "Target fixed duty cycle percentage (0-100).";
          };

          mode = lib.mkOption {
            type = lib.types.nullOr (
              lib.types.enum [
                "dc"
                "pwm"
              ]
            );
            default = null;
            description = "Optional output mode override (dc or pwm); null keeps chip default.";
          };
        };
      }
    );
    default = { };
    description = "Declarative static hwmon PWM fan speeds applied via udev.";
  };

  config = lib.mkIf (cfg != { }) {
    services.udev.extraRules = lib.concatStringsSep "\n" (lib.mapAttrsToList mkRule cfg);
  };
}
