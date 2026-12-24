#!/usr/bin/bash

function makeHeader() {
    echo "<!DOCTYPE html>"
    echo -e "<html lang=\"en\" data-language=\"enUS\">"
    echo "<head>"
    echo -e "\t<title>Docker Container Links</title>"
    echo -e "<link rel=\"stylesheet\" href=\"docklist.css\""
    echo "</head>"
    echo "<body>"
    echo "<table>"
}

function makeFooter() {
    echo "</table>"
    echo "</body>"

}

function makeLine() {
    echo "<tr>"
    echo -e "\t<div class=\"link-record\">"
    echo -e "\t\t<td><a href=\"http://192.168.1.5:$2\">$1:$2</a></td>"
    echo -e "<td><a href=\"http://192.168.1.5:$2\">Secure: $1:$2</a></td>"
    echo -e "\t</div>"
    echo -e "\t</tr>"
}


makeHeader

filename=$1
IFS=$'\n'
#for next in `cat $filename`; do
	    #echo "$next read from $filename" 
    #done
    #exit 0

cat $filename | while read LINE; do
    dockname=$(echo $LINE | cut -f 1)
    dockports=$(echo $LINE | cut -f2) 

    #echo $dockports
    IFS=', ' read -r -a PortList <<< $dockports
    #echo $dockname $dockports
    #echo -e $dockname "\tPort1:" $port1 "\tPort2:" $port2 "\tPort3:" $port3
    echo -e $dockname "\tHas " ${#PortList[@]} "\t" $dockports
    AllPortList=""
    i=0
    for portnum in ${PortList[@]}
        do  
            PubPortA=$(echo $portnum | cut -d "-" -f1)
            IFS=':' read -r -a PubPortTmp <<<$PubPortA
            ConPort=$(echo $portnum | cut -d "-" -f2)
            iCnt=${#PubPortTmp[@]}
            PubPort=${PubPortTmp[$iCnt-1]}
            if [ $(echo ${#AllPortList}) -lt 1 ]
            then
                AllPortList=$AllPortList":"$PubPort
                # echo -e "\tPublic Port" $i ": " $PubPort "\t\tContainer Port:  " $ConPort "\t\t" $portnum
                makeLine $dockname $PubPort
            fi
                if [[ "$AllPortList" != *"$PubPort"* ]]
                then
                #    echo -e "\tAlready processed port: " $PubPort "\t\t" $AllPortList
                #else #elif
                    # echo -e "\tPublic Port:  " $PubPort "\t\tContainer Port:  " $ConPort "\t\t" $portnum
                    makeLine $dockname $PubPort
                    AllPortList=$AllPortList":"$PubPort
                # else
                #    echo -e "\tAlready processed port: " $PubPort "\t\t" $AllPortList
                fi
            i+=1
        done
    done

makeFooter
