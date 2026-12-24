#!/bin/bash
# build temp ncdu file for reading...
#
DATA_FILE="/tmp/myroot_export.gz"

read -p "Do you want to rebiuld the data at this time [Y/n]?" REBUILD_NOW

if [[ ${REBUILD_NOW} -eq "Y" ]]; then
      sudo ncdu -1xo- / | gzip >${DATA_FILE}
fi 

if [[ -f ${DATA_FILE} ]]; then
	echo "Using data file.."
	ls -l ${DATA_FILE}
	zcat ${DATA_FILE} | ncdu -f-
else
	echo "Expected file: ${DATA_FILE}"
	echo "Data file does not exists... exiting."
	exit
fi
