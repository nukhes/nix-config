_:

{
  nixos.modules.common =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.hardware.hidraw;

      deviceType = lib.types.submodule {
        options = {
          vendorId = lib.mkOption {
            type = lib.types.strMatching "[0-9a-fA-F]{4}";
            description = "USB Vendor ID em hexadecimal de 4 dígitos (ex.: 1d57).";
          };

          productId = lib.mkOption {
            type = lib.types.strMatching "[0-9a-fA-F]{4}";
            description = "USB Product ID em hexadecimal de 4 dígitos (ex.: fa60).";
          };

          interfaceNumber = lib.mkOption {
            type = lib.types.nullOr (lib.types.strMatching "[0-9a-fA-F]{2}");
            default = null;
            description = ''
              Número opcional da interface USB (bInterfaceNumber, ex.: "02") para restringir
              o acesso hidraw apenas à interface vendor/controle, evitando expor interfaces
              de teclado/mouse no mesmo dispositivo composto.
              Quando null, aplica uaccess a todas as interfaces hidraw do VID:PID.
            '';
          };

          usbAccess = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = "Se true, também concede uaccess ao nó SUBSYSTEM==\"usb\" (libusb/WebUSB).";
          };

          description = lib.mkOption {
            type = lib.types.str;
            default = "";
            description = "Descrição opcional incluída como comentário na regra udev.";
          };
        };
      };

      mkRuleBlock =
        name: dev:
        let
          vid = lib.toLower dev.vendorId;
          pid = lib.toLower dev.productId;
          header = if dev.description != "" then "# ${name}: ${dev.description}" else "# ${name}";

          # Quando interfaceNumber é definido, usamos ENV{ID_USB_*} populados em
          # 60-persistent-hidraw.rules (usb_id), pois ATTRS{bInterfaceNumber} e
          # ATTRS{idVendor} residem em pais sysfs distintos e não dão match juntos.
          hidrawRule =
            if dev.interfaceNumber != null then
              let
                iface = lib.toLower dev.interfaceNumber;
              in
              ''KERNEL=="hidraw*", SUBSYSTEM=="hidraw", ENV{ID_USB_VENDOR_ID}=="${vid}", ENV{ID_USB_MODEL_ID}=="${pid}", ENV{ID_USB_INTERFACE_NUM}=="${iface}", MODE="0660", TAG+="uaccess"''
            else
              ''KERNEL=="hidraw*", SUBSYSTEM=="hidraw", ATTRS{idVendor}=="${vid}", ATTRS{idProduct}=="${pid}", MODE="0660", TAG+="uaccess"'';

          usbRule = ''SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{idVendor}=="${vid}", ATTR{idProduct}=="${pid}", MODE="0660", TAG+="uaccess"'';
        in
        lib.concatStringsSep "\n" (
          [
            header
            hidrawRule
          ]
          ++ lib.optional dev.usbAccess usbRule
        );

      rulesText = ''
        # Gerado declarativamente por modules/nixos/hidraw.nix
        # Prioridade 70 (< 73-seat-late.rules) garante que TAG+="uaccess" aplique ACLs de sessão.
      ''
      + lib.concatStringsSep "\n\n" (lib.mapAttrsToList mkRuleBlock cfg.devices)
      + "\n";

      hidrawUdevRules = pkgs.writeTextFile {
        name = "70-hidraw-devices-rules";
        destination = "/etc/udev/rules.d/70-hidraw-devices.rules";
        text = rulesText;
      };
    in
    {
      options.hardware.hidraw.devices = lib.mkOption {
        type = lib.types.attrsOf deviceType;
        default = { };
        description = ''
          Dispositivos HID declarativos com acesso user-space via uaccess (MODE=0660).
          Agnóstico de fabricante/host: compatível com WebHID (Chromium/Chrome), leitores
          nativos hidraw e ferramentas sob demanda.
        '';
      };

      config = {
        # Dispositivos HID conhecidos (novos periféricos ou modos wired/wireless
        # podem ser adicionados aqui ou em módulos específicos de host).
        hardware.hidraw.devices = {
          xenta-24g-receiver = {
            vendorId = "1d57";
            productId = "fa60";
            interfaceNumber = null;
            usbAccess = true;
            description = "Receptor 2.4GHz OEM (Xenta/Compx — todas as interfaces + USB)";
          };

          xenta-v3-wired = {
            vendorId = "1d57";
            productId = "215a";
            interfaceNumber = null;
            usbAccess = true;
            description = "Mouse Beken/Xenta V3 via cabo USB (todas as interfaces + USB)";
          };
        };

        services.udev.packages = lib.mkIf (cfg.devices != { }) [ hidrawUdevRules ];
      };
    };
}
