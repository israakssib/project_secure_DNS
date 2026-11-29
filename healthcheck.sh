#!/bin/bash
# healthcheck.sh — verifie que le labo DNS fonctionne correctement
# A lancer apres ./reset-lab.sh pour confirmer que tout est OK sans tout retaper a la main.
#
# Usage : ./healthcheck.sh

echo "=== 1. Verification des adresses IP (resolveur) ==="
IP_V4=$(docker exec clab-dns-lab-resolveur ip addr show eth1 2>/dev/null | grep -oP 'inet \K[\d.]+')
if [ "$IP_V4" == "10.53.0.53" ]; then
    echo "OK : resolveur a bien 10.53.0.53 sur eth1"
else
    echo "ECHEC : adresse IP attendue 10.53.0.53, trouvee '$IP_V4'"
fi

echo ""
echo "=== 2. Test de connectivite : client -> resolveur (doit reussir) ==="
if docker exec clab-dns-lab-client ping -c 3 -W 2 10.53.1.53 &> /tmp/ping1.log; then
    echo "OK : client peut joindre le resolveur (0% perte attendu)"
else
    echo "ECHEC : client ne peut pas joindre le resolveur !"
fi
grep "packet loss" /tmp/ping1.log

echo ""
echo "=== 3. Test d'isolation reseau : client -> racine (doit echouer) ==="
docker exec clab-dns-lab-client ping -c 3 -W 2 10.53.0.10 &> /tmp/ping2.log
LOSS=$(grep -oP '\d+(?=% packet loss)' /tmp/ping2.log)
if [ "$LOSS" == "100" ] || grep -qiE "network (is )?unreachable" /tmp/ping2.log; then
    echo "OK : isolation br-dns/br-lan respectee (aucune route possible, comme attendu)"
else
    echo "ATTENTION : le client a reussi a joindre 10.53.0.10 — l'isolation pourrait etre cassee !"
fi

echo ""
echo "=== 4. Test d'isolation Internet : aucun conteneur ne doit avoir de route par defaut ==="
FAIL=0
for N in racine tld ns1 resolveur attaquant dnsdist client; do
    ROUTE=$(docker exec clab-dns-lab-$N ip route show 2>/dev/null | grep "^default")
    if [ -z "$ROUTE" ]; then
        echo "OK : $N n'a pas de route vers Internet"
    else
        echo "ECHEC : $N a encore une route par defaut ($ROUTE)"
        FAIL=1
    fi
done
if [ "$FAIL" == "0" ]; then
    echo "OK : isolation Internet confirmee sur tous les conteneurs"
fi

echo ""
echo "=== 5. Chiffrement : DoT et DoH via dnsdist (apres ./resolveur/setup.sh) ==="
TLS_VERIF="+tls-ca=/tmp/ca.crt +tls-hostname=dnsdist.entreprise.lab"
for MODE in tls https; do
    if docker exec clab-dns-lab-client kdig @10.53.1.2 www.entreprise.lab A +$MODE $TLS_VERIF +short +timeout=2 +retry=1 2>/dev/null | grep -qx "10.53.0.80"; then
        echo "OK : $MODE repond via dnsdist, certificat verifie"
    else
        echo "ECHEC : $MODE ne repond pas (docker exec clab-dns-lab-dnsdist cat /var/log/dnsdist.log)"
    fi
done

echo ""
echo "=== 6. Acces direct au resolveur depuis le client (doit etre refuse, test T8) ==="
if docker exec clab-dns-lab-client kdig @10.53.1.53 www.entreprise.lab A +timeout=2 +retry=0 2>/dev/null | grep -q "status: REFUSED"; then
    echo "OK : le resolveur refuse le client, seul dnsdist peut l'interroger"
else
    echo "ATTENTION : le client interroge encore le resolveur directement"
fi

echo ""
echo "=== Healthcheck termine ==="
