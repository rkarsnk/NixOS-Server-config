# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).

{ ... }:

{
  imports =
    [ # Include the results of the hardware scan.
      ./os/hardware-configuration.nix
      ./os/system.nix
      ./os/storage.nix
      ./container/proxmox.nix
      ./container/epgstation.nix
      ./container/cmcut.nix
      ./container/commute2invoice.nix
    ];
}
