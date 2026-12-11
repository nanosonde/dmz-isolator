# Disclaimer

## No warranty, use at your own risk

This project is provided **"as is", without warranty of any kind**, as stated in the
[MIT license](https://github.com/nanosonde/dmz-isolator/blob/main/LICENSE). You use the
scripts, templates and instructions entirely at your own risk.

- **You can lose network access.** The setup changes the network, firewall and service
  configuration of your router and the network configuration of your Proxmox host. A mistake
  can lock you out of either device or take your home network offline. Have console access to
  the Proxmox host and a way to reset the router before you start.
- **There's no security guarantee.** The design is meant to isolate one exposed VM from your
  home network, and the [verification steps](verify.md) test this on the reference setup.
  That doesn't make it free of errors, and it doesn't make your setup secure. You're responsible
  for checking that the isolation works in your network, and for keeping the FritzBox, the
  router, the Proxmox host and the VM up to date.
- **Exposing a service to the internet is a risk in itself.** Anything you forward to the VM
  can be attacked. Harden the VM and the services on it.
- **Firmware and warranty.** Installing OpenWrt instead of the vendor firmware may void your
  device's warranty or vendor support. Firmware updates on any of the devices may change
  behaviour the design relies on.
- **Tested on one setup.** The guide was tested on the hardware and versions listed on the
  [home page](index.md#tested-on). Other models and versions may behave differently.

## Not affiliated, no endorsement

This is an independent community project. It is **not affiliated with, sponsored by or
endorsed by** FRITZ! GmbH (formerly AVM GmbH), Proxmox Server Solutions GmbH, the OpenWrt
project, Software Freedom Conservancy or GL.iNet. Their names are used only to describe which
products this guide works with.

## Trademarks

- **FRITZ!**, **FRITZ!Box** and **FRITZ!OS** are brands of FRITZ! GmbH (formerly AVM GmbH),
  Berlin. "FritzBox" in this project's name and text refers to these products.
- **Proxmox®** is a registered trademark of Proxmox Server Solutions GmbH.
- **OpenWrt** is a registered trademark of Software Freedom Conservancy, held on behalf of the
  OpenWrt project.
- **GL.iNet** and **Brume** are trademarks of their respective owner.

All other names and trademarks are the property of their respective owners.
