find . -type f -exec du -h {} + | sort -rh > /tmp/filelist.tmp
head -20 /tmp/filelist.tmp
