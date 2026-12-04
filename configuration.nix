# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).

inputs: { config, pkgs, ... }:

let
  system = pkgs.stdenv.hostPlatform.system;

  kt = import ./my-packages/all-packages.nix pkgs;
  llmAgentsPkgs = inputs.llm-agents.packages.${system};
in {
  imports = [
    ./hardware-configuration.nix
  ];

  nix.settings.experimental-features = "nix-command flakes";

  # Lanzaboote replaces the NixOS systemd-boot module (still systemd-boot, but with generations
  # signed by our own Secure Boot keys from `sbctl create-keys`).
  boot.loader.systemd-boot.enable = false;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.lanzaboote = {
    enable = true;
    pkiBundle = "/var/lib/sbctl";
    # Windows lives on its own ESP (nvme1n1p1, Samsung). A placeholder bootmgfw.efi on our ESP makes
    # systemd-boot show its auto "Windows Boot Manager" entry; with reboot-for-bitlocker, picking it
    # sets BootNext to the firmware's "Windows Boot Manager" entry and reboots, so Windows boots
    # straight from firmware and BitLocker's TPM PCRs stay as expected (no recovery key prompt).
    settings.reboot-for-bitlocker = true;
  };
  # systemd whose boot menu accepts Enter/Up/Down even when the firmware reports a stuck modifier
  # key (happens on this Dell after Windows hibernates; see the patch). Lanzaboote installs
  # systemd-boot from this package too.
  systemd.package = pkgs.systemd.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [ ./patches/systemd-boot-modifier-tolerant-keys.patch ];
  });
  # Lanzaboote has no extraFiles, so create the placeholder with tmpfiles (":" = mode only on create,
  # vfat can't chmod).
  systemd.tmpfiles.rules = [ "f /boot/EFI/Microsoft/Boot/bootmgfw.efi :0644 - - -" ];
  # Mount the ESP only on demand: systemd-boot (random-seed) and Dell firmware write to it at boot,
  # which would race with a hibernated system still holding it mounted.
  fileSystems."/boot".options = [ "noauto" "x-systemd.automount" "x-systemd.idle-timeout=1min" ];
  boot.supportedFilesystems = [ "ntfs" "ext4" ];
  boot.initrd.luks.devices = {
    root = {
      device = "/dev/disk/by-uuid/edec3467-8742-43b4-96f8-db6c2f1771e9";
      # device = "/dev/nvme0n1p2";
      preLVM = true;
    };
  };
  boot.kernelParams = [
    "btusb.enable_autosuspend=n"
    "pcie_aspm.policy=powersupersave"
  ];
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
  };

  networking.hostName = "nixos";
  networking.networkmanager.enable = true;
  networking.nameservers = [ "8.8.8.8" ];

  # RTC kept in UTC; dual-boot fix set on Windows side:
  # reg add "HKLM\System\CurrentControlSet\Control\TimeZoneInformation" /v RealTimeIsUniversal /t REG_DWORD /d 1
  time.timeZone = "Europe/London";
  i18n.defaultLocale = "en_US.UTF-8";
  i18n.extraLocaleSettings = {
    LC_ADDRESS = "pl_PL.UTF-8";
    LC_IDENTIFICATION = "pl_PL.UTF-8";
    LC_MEASUREMENT = "pl_PL.UTF-8";
    LC_MONETARY = "pl_PL.UTF-8";
    LC_NAME = "pl_PL.UTF-8";
    LC_NUMERIC = "pl_PL.UTF-8";
    LC_PAPER = "pl_PL.UTF-8";
    LC_TELEPHONE = "pl_PL.UTF-8";
    LC_TIME = "pl_PL.UTF-8";
  };

  services.xserver = {
    enable = true;
    displayManager.lightdm.enable = true;
    desktopManager.cinnamon.enable = true;
  };
  services.xserver.xkb = {
    layout = "pl";
    variant = "";
  };

  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };

  systemd.services.disable-wakeups =
    let disableWakeups = pkgs.writeShellScript "disable-wakeups" ''
      ${pkgs.gawk}/bin/awk '$3 == "*enabled" && $1 != "LID0" && $1 != "PBTN" {
        print $1 > "/proc/acpi/wakeup"
      }' /proc/acpi/wakeup
    '';
    in {
    description = "Disable unwanted ACPI wakeups";
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = [ disableWakeups ];
    };
  };

  users.users.kacper = {
    isNormalUser = true;
    description = "kacper";
    extraGroups = [ "networkmanager" "wheel" "scanner" "lp" "docker" ];
    packages = with pkgs; [];
  };

  services.displayManager.autoLogin.enable = true;
  services.displayManager.autoLogin.user = "kacper";

  programs.firefox.enable = true;

  nixpkgs.config.allowUnfree = true;

  nixpkgs.overlays = [
    inputs.my-packages.overlays.vte-overlay
  ];

  environment.systemPackages = with pkgs; [
    sbctl
    lm_sensors
    pciutils
    file
    htop
    fastfetch
    vim
    wget
    coreutils-full
    cntr
    gnumake
    gcc16.cc.libgcc
    gcc16

    cargo
    rustc
    libiconv
    openssl
    pkg-config
    btop

    (python314.withPackages (p: [ p.keyboard p.pyautogui p.sympy p.scipy p.pip p.termcolor p.tqdm p.mypy p.types-tqdm p.requests p.numpy p.matplotlib p.icecream p.jupyterlab p.ipykernel p.jupyter p.notebook ]))
    libreoffice
    ghidra
    # nasm
    # gdb
    gparted
    discord
    vlc
    simple-scan
    kt.upm
    kt.cp-setup
    kt.utils
    mangohud
    transmission_4-qt
    protonup-ng # you have to run this
    localsend
    dconf2nix
    texlive.combined.scheme-full
    google-chrome
    wine64
    # kt.pdf-gear
    # jetbrains.idea-community-bin
    jetbrains.rust-rover
    prismlauncher
    calibre
    llmAgentsPkgs.codex
    llmAgentsPkgs.claude-code
    inputs.my-packages.packages.${system}.mcaselector
  ];

  programs.java = {
    enable = true;
    package = pkgs.jdk25;
  };

  fonts.packages = with pkgs; [
    noto-fonts
    noto-fonts-cjk-sans
    noto-fonts-color-emoji
    liberation_ttf
    fira-code
    fira-code-symbols
    mplus-outline-fonts.githubRelease
    dina-font
    proggyfonts
    corefonts
    vista-fonts
  ];

  documentation.man.generateCaches = false;
  programs.fish = {
    enable = true;
    interactiveShellInit = ''
      ${pkgs.any-nix-shell}/bin/any-nix-shell fish --info-right | source
    '';
  };
  users.defaultUserShell = pkgs.fish;

  programs.vim = {
    enable = true;
    defaultEditor = true;
  };
  programs.nix-ld.enable = true;

  virtualisation.docker.enable = true;

  services.printing.enable = true;
  services.printing.drivers = [
    kt.dcpt500wlpr
    kt.dcpt500w-cupswrapper
  ];

  hardware.printers = {
    ensurePrinters = [
      {
        name = "DCP-T500W-3";
        deviceUri = "lpd://192.168.100.3/BINARY_P1";
        model = "brother_dcpt500w_printer_en.ppd";
      }
      {
        name = "DCP-T500W-4";
        deviceUri = "lpd://192.168.100.4/BINARY_P1";
        model = "brother_dcpt500w_printer_en.ppd";
      }
    ];
  };

  # Scanner
  hardware.sane.enable = true;
  hardware.sane.brscan5 = {
    enable = true;
    netDevices = {
      brother3 = {
        ip = "192.168.100.3";
        model = "DCP-T500W";
      };
      brother4 = {
        ip = "192.168.100.4";
        model = "DCP-T500W";
      };
    };
  };

  services.xserver.videoDrivers = [ "nvidia" ];
  hardware.nvidia.modesetting.enable = true;
  hardware.nvidia.open = false;
  # RTD3: power the dGPU off when idle (otherwise it idles at ~13W in P3)
  hardware.nvidia.powerManagement.enable = true;
  hardware.nvidia.powerManagement.finegrained = true;
  # iGPU VA-API so browsers decode video on hardware instead of the CPU
  hardware.graphics.extraPackages = [ pkgs.intel-media-driver ];
  hardware.nvidia.prime = {
    # sync.enable = true;
    offload = {
      enable = true;
      enableOffloadCmd = true;
    };
    intelBusId = "PCI:0:2:0";
    nvidiaBusId = "PCI:1:0:0";
  };

  environment.sessionVariables = {
    STEAM_EXTRA_COMPAT_TOOLS_PATHS = "\${HOME}/.steam/root/compatibilitytools.d";
    LIBVA_DRIVER_NAME = "iHD";
  };

  programs.steam = {
    enable = true;
    dedicatedServer.openFirewall = true;
    localNetworkGameTransfers.openFirewall = true;
    gamescopeSession.enable = true;
  };
  programs.gamemode.enable = true;

  services.openssh = {
    enable = true;
    openFirewall = false;
  };

  services.zerotierone = {
    enable = true;
    joinNetworks = [
      "b9a18a606fee7516"
    ];
  };
  networking.firewall.trustedInterfaces = [ "zt3hhgiflz" ];

  networking.firewall.allowedTCPPorts = [ 53317 8010 ]; #localsend gnomecast
  networking.firewall.allowedUDPPorts = [ 53317 5353 ]; #localsend device-discovery
  networking.firewall.allowedUDPPortRanges = [{ from = 32768; to = 61000; }];   # For Streaming


  system.stateVersion = "25.05";
}

# To run manually:
# protonup
# sudo nix-channel --add https://nixos.org/channels/nixos-unstable nixos
# sudo nix-channel --update

#todo2: nixos hardware

# To restart wifi
# sudo modprobe -r iwlwifi
# sudo modprobe iwlwifi
