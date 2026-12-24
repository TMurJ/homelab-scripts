#!/bin/bash

# find all files to grep the classes and definitions
find . -type f | while IFS= read -r filename; do
	#process each file
	echo "Filename: ${filename}"
	grep -E 'class |def |import ' ${filename}
	#any other processing of the file would go here
done
