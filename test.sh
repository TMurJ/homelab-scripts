getAns=""
read -p "Data mount point, $MOUNTDIR, will be created. Do you want to continue?  Yes/no: " -n 1 -r
echo
echo $REPLY
if [[ $REPLY =~ ^[Yy]$ ]] ; then
	echo "Creating volume data dir..."
else
	echo "GetAns,$REPLY, not Yes..."
fi
