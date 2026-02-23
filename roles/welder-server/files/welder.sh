#!/bin/bash

# This is the Welder helper script that can show the current config or 
# perform the actions: Enable / Disable / Rescue / Install

INFO='\e[36m'
GOOD='\e[32m'
WARN='\e[33m'
ERROR='\e[31m'
GREY='\e[90m'
END='\e[0m'

DNSMASQ_HOSTS="/etc/dnsmasq.d/hosts.conf"
IPXE="/usr/share/nginx/html/ipxe"
SYS_RESCUE="/usr/share/nginx/html/systemrescue"

echo -e "${INFO}WELDER - Shaping Bare Metal${END}"

Show_Config() {
  echo "The following targets are configured"
  grep dhcp-host $DNSMASQ_HOSTS | while read -r line
  do
    echo -n ":- "
    preMode="$GOOD"
    postMode="$END"
    preScript="$INFO"
    host=$( echo "$line" | awk -F, '{print $3}' )
    script=$( grep "^#.*Script" $SYS_RESCUE/${host}.sh 2> /dev/null | awk '{print $2}' )
    [[ "$script" == "INSTALL" ]] && { preScript="$GOOD"; }
    mode=$( grep "^#.*Script" $IPXE/${host} 2> /dev/null | awk '{print $2}' )
    [[ "$mode" == "Rescue" ]] || { preMode="$INFO"; postMode="$GREY"; preScript=""; }
    if [[ "$line" =~ ^# ]]; 
    then
      dhcp="${ERROR}Ignored${GREY}";
      preMode=""
      postMode=""
      preScript=""
    else
      dhcp="${GOOD}Enabled${END}";
    fi
    echo -e "${INFO}$host${END} has DCHP $dhcp, iPXE mode is $preMode$mode$postMode and script is $preScript$script $END"
  done
}

Usage() {
  echo "Usage is:"
  echo "  $0 [ -dd | -de | -ie | -il | -is | -si | -sr ] <hostname>"
  echo """
Where:
  -dd DHCP Disabled for the given host
  -de DHCP Enabled for the given host
  -ie sets the iPXE to ENABLE the SystemRescue boot
  -il sets the iPXE boot into LOCAL boot mode
  -is sets the iPXE boot into SHELL mode (debug)
  -si sets the SystemRescue script to INSTALLER
  -sr sets the SystemRescue into script to RESCUE
"""
}

###################################################################################################

if [[ "$#" == "0" ]] 
then
  Show_Config
  echo "Please use the -h option to get some help"
  exit 0
fi

[[ "$1" == "-h" ]] && { Usage; exit 0; }

[[ "$#" == "2" ]] || { echo -e "${ERROR}Please supply just two parameters${END} ... use '-h' for some help"; exit 1; }

TARGET="$2"

case "$1" in
  "-dd")
    echo "Disabling $TARGET from DHCP config"
    sed "/$TARGET/ s/^dhcp/#dhcp/" -i $DNSMASQ_HOSTS
    systemctl restart dnsmasq
    ;;
  "-de")
    echo "Enabling $TARGET in DHCP config"
    sed "/$TARGET/ s/^#//" -i $DNSMASQ_HOSTS
    systemctl restart dnsmasq
    ;;
  "-ie")
    echo "Enabling iPXE RESCUE boot for $TARGET"
    cd $IPXE
    cat rescue > ${TARGET}
    ;;
  "-il")
    echo "Enabling iPXE LOCAL boot for $TARGET"
    cd $IPXE
    cat local > ${TARGET}
    ;;
  "-is")
    echo "Enabling iPXE SHELL for $TARGET"
    cd $IPXE
    cat shell > ${TARGET}
    ;;
  "-si")
    echo "Setting $TARGET to run INSTALLATION script"
    cd $SYS_RESCUE
    cp ../install.sh ${TARGET}.sh
    ;;
  "-sr")
    echo "Setting $TARGET to run SYSTEM-RESCUE shell"
    cd $SYS_RESCUE
    cp ../rescue.sh ${TARGET}.sh
    ;;
  *)
    echo -e "${ERROR}Unknown option '$1'${END} ... try using '-h' for some help"
    exit 2
esac
