#!/bin/bash

# ping all IP addresses
rm pinglist
for n in {1..254};
do
	echo $n
	ping -c 1 192.168.1.$n >>./pinglist
done
grep 'bytes from' ./pinglist
