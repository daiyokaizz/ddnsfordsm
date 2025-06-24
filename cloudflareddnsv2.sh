#!/bin/bash
set -e;

ipv4Regex="((25[0-5]|(2[0-4]|1{0,1}[0-9]){0,1}[0-9])\.){3,3}(25[0-5]|(2[0-4]|1{0,1}[0-9]){0,1}[0-9])"
ipv6Regex="(([0-9a-fA-F]{1,4}:){7,7}[0-9a-fA-F]{1,4}|([0-9a-fA-F]{1,4}:){1,7}:|([0-9a-fA-F]{1,4}:){1,6}:[0-9a-fA-F]{1,4}|([0-9a-fA-F]{1,4}:){1,5}(:[0-9a-fA-F]{1,4}){1,2}|([0-9a-fA-F]{1,4}:){1,4}(:[0-9a-fA-F]{1,4}){1,3}|([0-9a-fA-F]{1,4}:){1,3}(:[0-9a-fA-F]{1,4}){1,4}|([0-9a-fA-F]{1,4}:){1,2}(:[0-9a-fA-F]{1,4}){1,5}|[0-9a-fA-F]{1,4}:((:[0-9a-fA-F]{1,4}){1,6})|:((:[0-9a-fA-F]{1,4}){1,7}|:)|fe80:(:[0-9a-fA-F]{0,4}){0,4}%[0-9a-zA-Z]{1,}|::(ffff(:0{1,4}){0,1}:){0,1}((25[0-5]|(2[0-4]|1{0,1}[0-9]){0,1}[0-9])\.){3,3}(25[0-5]|(2[0-4]|1{0,1}[0-9]){0,1}[0-9])|([0-9a-fA-F]{1,4}:){1,4}:((25[0-5]|(2[0-4]|1{0,1}[0-9]){0,1}[0-9])\.){3,3}(25[0-5]|(2[0-4]|1{0,1}[0-9]){0,1}[0-9]))"
# proxy="true"
# ask for existing proxy, don't override it <.<

# DSM Config
username="$1"
password="$2"
hostname="$3"
ipAddr="$4"
ipType=${hostname:0:4}
hostname=${hostname:5}
ipTodo=$ipAddr
reqMethod="POST"

ipv4Local=$(ip addr show eth0|grep -A1 'inet [^f:]'|sed -nr 's#^ +inet ([0-9.]+)/[0-9]+ brd [0-9./]+ scope global .*#\1#p')
ipv6Local=$(ip -o addr show eth0|/bin/grep -v deprecated|/bin/grep ' inet6 [^f:]'|/bin/sed -nr 's#^.+? +inet6 ([a-f0-9:]+)/.+? scope global .*? valid_lft ([0-9]+sec) .*#\2 \1#p'|/bin/grep 'ff:fe'|/usr/bin/sort -nr|/usr/bin/head -n1|/usr/bin/cut -d' ' -f2)

recType4="A"
recType6="AAAA"
recType="A"

if [[ $ipType = "ipv6" ]]; then
    recType=$recType6;
	ipTodo=$ipv6Local;
	else if [[$ipType = "ipv4" ]]; then
	        ipTodo=$ipv4Local;
		 else
		    hostname="$3";
			ipTodo=$ipAddr;
		 fi	
fi
echo "start... ================= " >> /sbin/ddnsv2.log
echo "username:"$username "password:"$password "hostname:"$hostname "ipAddr:"$ipAddr "ipv6:"$ipv6 >> /sbin/ddnsv2.log

listDnsApi="https://api.cloudflare.com/client/v4/zones/${username}/dns_records?type=${recType}&name=${hostname}"
res=$(curl -s -X GET "$listDnsApi" -H "Authorization: Bearer $password" -H "Content-Type:application/json")

echo "listDnsApi:" $listDnsApi >> /sbin/ddnsv2.log
echo "res:" $res >> /sbin/ddnsv2.log

reqOK=$(echo "$res" | jq -r ".success")

if [[ $reqOK != "true" ]]; then
    echo "auth error.";
    exit 1;
fi

recId=$(echo "$res" | jq -r ".result[0].id")

if [[ $recId = "null" ]]; then
    if [[ $recType = $recType6  ]]; then
        recTypeTemp=$recType4;
	else
        recTypeTemp=$recType6;
    fi
	listDnsApi="https://api.cloudflare.com/client/v4/zones/${username}/dns_records?type=${recTypeTemp}&name=${hostname}"
	res=$(curl -s -X GET "$listDnsApi" -H "Authorization: Bearer $password" -H "Content-Type:application/json");
	echo "A record has been add.:" $res >> /sbin/ddnsv2.log;
	echo "req:"$listDnsApi >> /sbin/ddnsv2.log;
	recId=$(echo "$res" | jq -r ".result[0].id");
fi

recIp=$(echo "$res" | jq -r ".result[0].content")
recProx=$(echo "$res" | jq -r ".result[0].proxied")

opApi="https://api.cloudflare.com/client/v4/zones/${username}/dns_records"

if [[ $recId = "null" ]];then
    recProx="false"
else
	if [[ $recType = $recType4 ]]&&[[ $ipv4Local = $recIp ]];then
        echo "nochg";
		echo "noChg" >> /sbin/ddnsv2.log;
        exit 0;
    else
        if [[ $ipv6Local = $recIp ]];then
            echo "nochg";
		    echo "noChg" >> /sbin/ddnsv2.log;
            exit 0;
        fi
	fi
	reqMethod="PUT";
	opApi="${opApi}/${recId}";
fi

echo "opAPI:"$opApi >> /sbin/ddnsv2.log;
res=$(curl -s -X $reqMethod "$opApi" -H "Authorization: Bearer $password" -H "Content-Type:application/json" --data "{\"type\":\"$recType\",\"name\":\"$hostname\",\"content\":\"$ipTodo\",\"proxied\":$recProx}")
resSuccess=$(echo "$res" | jq -r ".success")

echo "body:""{\"type\":\"$recType\",\"name\":\"$hostname\",\"content\":\"$ipTodo\",\"proxied\":$recProx}" >> /sbin/ddnsv2.log
echo "res:""$res" >> /sbin/ddnsv2.log

if [[ $resSuccess = "true" ]]; then
    echo "good";
else
    echo "badauth";
fi
