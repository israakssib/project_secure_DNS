
#!/bin/sh
# Relance BIND sur racine, tld et ns1
for n in racine tld ns1; do
  docker exec clab-dns-lab-$n pkill named 2>/dev/null
  docker exec clab-dns-lab-$n named -c /etc/bind/named.conf
  echo "$n : named relance"
done
