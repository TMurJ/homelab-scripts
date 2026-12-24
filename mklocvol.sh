#!/bin/bash
baseDir="/mnt/data"

if [ $# -lt 2 ];then
	echo "Error: required arguments not supplied... exiting."
	echo "Sytax: $0 vol_name mount_dir_name,  vol_name=Docker Volume name, mount_dir_name=mount directory of persistent data location."
	exit -1
fi

volName=$1
mountDir=$2

docker volume create -d local-persist -o mountpoint=${baseDir}/${mountDir} --name=${volName}

ls -la ${baseDir}/${mountDir}
docker volume inspect ${volName}
