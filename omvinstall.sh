sudo apt update
sudo apt upgrade

wget -O - https://raw.githubusercontent.com/OpenMediaVault-Plugin-Developers/installScript/master/install  >./omvget.sh

sudo chmod +x ./omvget.sh

sudo ./omvget.sh -r -n

echo "It is recommended to reboot after installation."

echo "Default user: admin"
echo "default admin password:  openmediavault"

echo "To acccess OMV main login page:  "
echo "point browser to " $(hostname -I)



