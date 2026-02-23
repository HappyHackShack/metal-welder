# WELDER - Shaping bare metal into useful objects

## Overview

Welder is mainly an ansible playbook (with a few other bits) that can configure one or more other servers to be a PXE based installer of cloud images onto bare metal target hosts.

You are expected to be familiar with ansible, playbooks and the PXE process, so these instructions may seem daunting if you are not.

The playbook installs and configures standard packages to perform the deployments so there is no bespoke code to speak of. To keep things simple, it expects the target machine to perform a UEFI boot.

### The Process in a Nutshell

- dnsmasq is used to serve IP addresses to DHCP requests, which include the next-server option to enable PXE booting
- dnsmasq is also used as the TFTP server to provide the iPXE boot environment
- iPXE then fetches a script over HTTP which loads and boots the [system-rescue OS](https://www.system-rescue.org/)
- system-rescue then fetches a bash script which will do one of two things depending on which was configured:
    - Drop into the system rescue shell (which is a full bash shell); or
    - Perform an installation:
        - Download the cloud image and cloud-init data
        - Write the image and cloud-init data to disk
        - Callback to notify install completion
        - Reboot

### Getting Started

1. Configure the ansible inventory for the build hosts that you want to create and manage, and the cloud images that you want to use
1. Configure the 'global' variables in the **all.yaml** - this includes your DNS domain and which cloud images you want and where to get them from
1. For each of the servers you put in your inventory, configure the host_vars for it; which includes set-up information about it's network and all of the target hosts it will be deploying to.

Finally, just run the playbook !

```bash
# Prepare your workstation, by pulling all the images needed
ansible-playbook prepare.yaml

# Next run the Install and Config phases
ansible-playbook welders.yaml

# In the future, when you change the list of target hosts, just re-run the Config section
ansible-playbook welders.yaml -t config
```

NOTE: whenever you run config, it will place all hosts in the DHCP ignore state (this is a failsafe)

### A Note on Cloud Images

Testing has been performed using Rocky 10 Base (and LVM) Qcow2 images - Note: the LVM version does not expand the root file-system during initial boot.

The prepare phase expects a qcow2 image and will convert it to raw format before gzip'ing it (merely to save space and bandwidth).

## Tools Used

(*) Note, it would be possible to use Alpine as the rescue / live distribution, IF the required repositories are available. It was decided to use SystemRescue in order to keep the deployment and process self contained.

### Dnsmasq

The configuration files are placed in `/etc/dnsmasq.d` ; there are two, one for the global / server settings (welder.conf) and one for all the hosts (hosts.conf).

Dnsmasq also provides the initial iPXE EFI file over TFTP from the standard `/var/lib/tftpboot` directory.

Dnsmasq is very well documented, so no more needs explaining here.

### iPXE

iPXE is the [open source boot firmware](https://ipxe.org/) that is much more advanced that basic PXE environments and we use it for it's custom scripting, but mainly that it then works over a choice of protocols, including HTTP.

Thus, it is the only file needed to be transferred over TFTP.

### System-Rescue

This is an Arch Linux based Live ISO distribution that means it does not require access to any repositories or other network resources in order to boot into RAM. It also has two main advantages:
- it has the tools that are expected, should you be performing a rescue on an ex-working server
- is able to be configured to download and run a (bash) script at the end of the boot phase

In order to network boot this, a few files are extracted from the ISO and put in the HTML directory; these are:
- vmlinuz - the kernel
- sysresccd.img - the initrd
- airootfs.sfs - the root file system (in squashFS format)

### NGINX

This is just used as a plain web-server, using the default `/usr/share/nginx/html` directory; within which are:
- ./ - this just contains the cloud images (and sysrescue ISO, which isn't used after the initial installation)
- cidata - contains a directory for each target host with the cloud-init files
- ipxe - contains the stage1 script that iPXE downloads that boots systemrescue
- systemrescue - contains the boot files (discussed above) plus the post-boot script for each host

## The Process in More Detail

The boot process has a number of steps and phases, which may or may not end in a deployment.

### Stage 0 - Configuration

Runing the *config* phase of the playbook uses the target host information, an example of which is:

```yaml
  - hostname: batman            # This is the shortname of the host that is used during the process
                                # and set during cloud-init
    ip: 172.16.1.10             # The IP address to use during and DHCP and set on during cloud-init
    mac: '20:45:35:46:4e:ab'    # The MAC address of the interface doing the PXE
    interface: enp0s31f6        # The name of the interface to be configure by cloud-init
    disk: /dev/sda              # The device that will be written during installation (*** To Do ***)
    cloud_tag: rocky10-1-lvm    # The tag of the image to install (defined in the main config)
```

After the *config* phase of the playbook has been run, the necessary files are put in place:
- dnsmasq hosts.conf contains the MAC address, IP Address and hostname (short name, not an FQDN)
- html/systemrescue/\<host\>.sh - this is either a rescue script (that does nothing) or the installation script
 
On the '*welding*' machine, you can then run the following commands:

```bash
# Enable the PXE boot process (via DHCP)
welder -de target01
# Enable the iPXE boot of system-rescue
welder -ie target01
# Run the rescue script after boot
welder -sr target01
# OR, Run the install script after boot
welder -si target01
# Check the status of host configurations
welder
```

Turning ON or power cycling the machine will start the process (assuming PXE is enabled in the BIOS).

### Stage 1 - PXE and iPXE

The PXE firmware starts DHCP and should get it's IP address and the EFI *filename* to fetch and run (ipxe.efi).

iPXE (EFI) will start and perform DHCP again, but this time, it sets the userclass option to be "iPXE" - this is used to by dnsmasq to respond with an IP address and the *filename* of the ipxe script (stage1).

#### Stage1 Script

This script will chain load the host specific file, that will be one of the following:

- local - exit from iPXE and allow the next (local) boot option to run
- shell - just start an iPXE shell
- rescue - configure the location of initrd & kernel and kernel options, before starting an OS boot.

### Stage 2 - SystemRescue

The stage1 script defines the systemrescue files to be fetched over HTTP, which then boots a 'live' OS.

Once booted it fetches the autorun script (this feature is built in).

**Autorun** will set the hostname before fetching and executing a host specific bash script.

The content of this script is set by the mode (rescue or install).

### Stage 3a - Rescue Mode

If using the rescue script, then nothing happens, allowing the boot process to fall through to the rescue shell, that SystemRescue is designed to do.

It is now possible to run commands against the target system, or indeed, fetch any other script you like and run that.

### Stage 3b - Installation Mode

The install script has the following steps:

- fetch the cloud image and cloud-init files
- writes the cloud image to `/dev/sda`
- creates a small partition at the end of the disk (labelled "CIDATA")
- puts the cloud-init files into this new partition
- makes a callback request to signal completion
- reboots

### Stage 3c - Callback

Whilst not strictly necessary, a completion callback web request is made that will put the host back into iPXE local mode (rather than a potential persistent installation loop).

When NGINX receives a URL like "/callback/target", it performs a proxy_pass onto localhost:8080.

- a systemd socket (welder-callback) is configured to listen on port 8080, which then kicks off it's related service when a connection is made
- the welder-callback service just runs a callback bash script
- the bash script extracts the hostname from the URL and calls the welder script to put the host into local boot mode

This all works because the relevant config files are owned by the nginx user and the service runs as the nginx user.
