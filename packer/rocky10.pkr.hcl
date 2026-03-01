packer {
  required_plugins {
    qemu = {
      version = ">= 1.1.4"
      source  = "github.com/hashicorp/qemu"
    }
  }
}

source "qemu" "rocky10" {
  #iso_url          = "https://dl.rockylinux.org/pub/rocky/10/isos/x86_64/Rocky-10.1-x86_64-minimal.iso"
  #iso_checksum     = "5aafc2c86e606428cd7c5802b0d28c220f34c181a57eefff2cc6f65214714499"
  iso_url          = "file:///home/james/Downloads/Rocky-10.1-x86_64-minimal.iso"
  iso_checksum     = "none"
  output_directory = "r10.out"
  shutdown_command = "echo 'billybob' | sudo -S /sbin/halt -h -p"
  ssh_username     = "builder"
  ssh_password     = "billybob"
  ssh_timeout      = "20m"
  
  # Hardware Specs
  cpus             = 2
  memory           = 2048
  disk_size        = "10G"
  accelerator      = "kvm"
  headless         = false # Set to false to see the installer GUI
  qemuargs         = [
    ["-cpu", "host"] 
  ]
  use_pflash = true
  firmware = "/usr/share/edk2/ovmf/OVMF_CODE.fd"

  # Kickstart Delivery
  http_directory   = "http"
  boot_wait        = "3s"
  boot_command     = [
    "<up>e<down><down><end><wait> inst.ks=http://{{ .HTTPIP }}:{{ .HTTPPort }}/ks.cfg<f10>"
  ]
}

build {
  sources = ["source.qemu.rocky10"]

  # Step 1: Upload to /tmp
  provisioner "file" {
    source      = "cinit/"
    destination = "/tmp/"
  }

  # Step 2: Move files
  provisioner "shell" {
    inline = [
      "sudo mkdir /boot/cloud",
      "sudo mv /tmp/99_datasource.cfg /etc/cloud/cloud.cfg.d",
    ]
  }

}
