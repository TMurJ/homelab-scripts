#this is a pre-requisite for installing and configuring Pi hole	

sudo systemctl status systemd-resolved.service
echo "Stopping..."
sudo systemctl stop systemd-resolved.service

echo "Disabling..."
sudo systemctl disable systemd-resolved.service 
sudo systemctl status systemd-resolved.service
