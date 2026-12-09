# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).

{ inputs, ... }:

{
  imports =
    [ # Include the results of the hardware scan.
      ./os/hardware-configuration.nix
      ./os/system.nix
      ./os/storage.nix
      ./container/proxmox.nix
      ./container/epgstation.nix
      # 録画TSのCMカット＋エンコード用WebUI(cmcut)。本体は rkarsnk/cmcut_app のflakeが提供する。
      inputs.cmcut_app.nixosModules.cmcut
      ./container/commute2invoice.nix
    ];
}
