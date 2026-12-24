#!/bin/bash
baseDir="/mnt/data"

if [ $# -lt 2 ];then
	echo "Error: required arguments not supplied... exiting."
	echo "Sytax: $0 vol_name mount_dir_name,  vol_name=Docker Volume name, mount_dir_name=mount directory of persistent data location."
	exit -1
fi

volName=$1
mountDir=$2

if [ $1 == "--help" ];then
	echo "Syntax:  $0 vol_name dir_file_name to store data"
	echo "$0 is used to make a Docker Volume"
	echo "args include:"
	echo "   First Arg = 'Volume_Name'"
	echo "   Second Arg = 'Mount point (directory) on hdd to ln to monitor."
	echo ""
	echo "Volume does not exists...you are prompted to confirm it's creation."
	exit 0
fi


echo "Creating persistent volume: $volName"
echo "The actual data will be located at: $baseDir/$mountDir"

#$ docker volume create <myVolume>
docker volume inspect $volName
if [ $? == 0 ];then
	echo "Volume already exists..."
else
	echo -n "Volume does not exists. $volName will be created. Do you want to continue? [Yes|no]: "
	read getAns
	if [ $getAns == "Yes" ]; then
		echo "Creating Docker Volume $volName..."
		echo "docker volume create $1"
		read proceedX
		docker volume create $volName
		if [ $? == 0 ];then
			echo "Volume created..."
			docker volume inspect $volName
		fi
	else
		exit -1
	fi
fi

if [ -d /mnt/data/$2 ];then
	echo "Volume data mount dir,$baseDir/$mountDir, already exists."
else
	read -p "Data mount point, $baseDir/$mountDir, will be created. Do you want to continue?  Yes/no: " getAns
	if [ $getAns == "Yes" ]; then
		echo "Creating volume data dir..."
		mkdir /mnt/data/$mountDir
		echo -n "-directory created..." 
		ls -a /mnt/data/$mountDir
	else
		exit -1
	fi
fi

if [ -f "/var/lib/docker/volumes/$volName/_data/*" ];then
	echo "Data exists in the volume already... making backup."
	tar -cvf $baseDir/$mountDir/vol_bkp.tar /var/lib/docker/volumes/$volName/_data/*
	bkpMade=1
else
	rm -rf /var/lib/docker/volumes/$1/_data
	bkpMade=0
fi

if [ $bkpMade == 1 ];then
	read -p "Do you want to restore the date from the existing volume? [Yes|no]: " getAns
	if [ $getAns == "Yes" ];then
		tar -xvf $baseDir/$mountDir/vol_bkp.tar /var/lib/docker/$volName/_data/*
	fi
fi

# if you already have data in your volume, you should copy it to `/mnt/<myVolume>` now
echo "Link created for volume data to Docker volume location."
ln -s $baseDir/$mountDir /var/lib/docker/volumes/$volName/_data
ls -l /var/lib/docker/volumes
echo ""
echo "Listing Files in Docker Volume:"
ls -l /var/lib/docker/volumes/$volName

##end of script
