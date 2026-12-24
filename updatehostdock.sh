#!/bin/bash

#set up dockge stacks dir files
stacks_dir="/mnt/data/stacks"
src_stacks_dir="/home/tjm/scripts/docker/dockge"

#make suer directory exists
if [ ! -d ${stacks_dir} ]; then
    echo "Unable to locate stacks directory ${stacks_dir} - exiting"
    exit 1
fi

if [ ! -d ${src_stacks_dir} ]; then
    echo "Unable to locate source stacks directory ${src_stacks_dir} - exiting"
    exit 1
fi  

#create the directories on the hosts
echo "Creating directories under stack..."
sudo mkdir -p ${stacks_dir}/{_shared,_template}
sudo chown -R 1000:1000 ${stacks_dir}/{_shared,_template}

#copy _shared files
echo "Copy files for _shared..."
dest_dir=${stacks_dir}/_shared

if [ ! -f ${src_stacks_dir}/_shared/master.env ]; then
    echo "Unable to locate source file ${src_stacks_dir}/_shared/master.env - exiting"
    exit 1
else
    echo "Copying ${src_stacks_dir}/_shared/master.env to ${dest_dir}"  
    sudo cp -p -- ${src_stacks_dir}/_shared/master.env ${dest_dir}
fi

sudo ln -s ${stacks_dir}/_template/compose.yaml ${dest_dir}/template.yaml
if [ $? -eq 0 ]; then
    echo "Link created successfully"
    ls -l ${dest_dir}/template.yaml
else
    echo "Failed to create link"
fi

#copy _template files
echo "Copy files for _template..."
dest_dir=${stacks_dir}/_template

if [ ! -f ${src_stacks_dir}/_template/compose.yaml ]; then
    echo "Unable to locate source file ${src_stacks_dir}/_template/compose.yaml - exiting"
    exit 1
else
    echo "Copying ${src_stacks_dir}/_template/compose.yaml to ${dest_dir}"  
    sudo cp -p -- ${src_stacks_dir}/_template/compose.yaml ${dest_dir}
fi

sudo ln -s ${stacks_dir}/_shared/master.env ${dest_dir}/.env
if [ $? -eq 0 ]; then
    echo "Link created successfully"
    ls -l ${dest_dir}/compose.yaml
else
    echo "Failed to create link"
fi
 
echo "Installng inotify-tools"
sudo apt update && sudo apt install -y inotify-tools

SYSSRC="/home/tjm/scripts/_sysonly"

echo "Create dockge watch script..."
if [ ! -f ${SYSSRC}/dockge-stack-watcher.sh ]; then
    echo "Unable to locate source file ${SYSSRC}/dockge-stack-watcher.sh - exiting"
    exit 1
else
    sudo cp ${SYSSRC}/dockge-stack-watcher.sh /usr/local/bin/dockge-stack-watcher.sh
    sudo chmod +x /usr/local/bin/dockge-stack-watcher.sh
    ls -l /usr/local/bin/dockge-stack-watcher.sh
fi

echo "Create the service..."
if [ ! -f ${SYSSRC}/dockge-stack-watcher.service ]; then
    echo "Unable to locate source file ${SYSSRC}/dockge-stack-watcher.service - exiting"
    exit 1
else
    sudo cp ${SYSSRC}/dockge-stack-watcher.service /etc/systemd/system/
fi

echo "Enable the watcher service..."
sudo systemctl daemon-reload
sudo systemctl enable --now dockge-stack-watcher.service

sudo systemctl status dockge-stack-watcher.service

#journalctl -u dockge-stack-watcher.service -f
echo "journalctl -u dockge-stack-watcher.service -f"

