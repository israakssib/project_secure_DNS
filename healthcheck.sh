#!/bin/bash
# healthcheck.sh — verifie que le labo DNS fonctionne correctement
# A lancer apres ./reset-lab.sh pour confirmer que tout est OK sans tout retaper a la main.
#
# Usage : ./healthcheck.sh

echo "=== 1. Verification des adresses IP (resolveur) ==="
IP_V4=$(docker exec clab-labo-dns-resolveur ip addr show eth1 2>/dev/null | grep -oP 'inet \K[\d.]+')
if [ "$IP_V4" == "10.53.0.53" ]; then
    echo "OK : resolveur a bien 10.53.0.53 sur eth1"
else
    echo "ECHEC : adresse IP attendue 10.53.0.53, trouvee '$IP_V4'"
fi

echo ""
echo "=== 2. Test de connectivite : client -> resolveur (doit reussir) ==="
if docker exec clab-labo-dns-client ping -c 3 -W 2 10.53.1.53 &> /tmp/ping1.log; then
    echo "OK : client peut joindre le resolveur (0% perte attendu)"
else
    echo "ECHEC : client ne peut pas joindre le resolveur !"
fi
grep "packet loss" /tmp/ping1.log

echo ""
echo "=== 3. Test d'isolation : client -> racine (doit echouer, 100% perte) ==="
docker exec clab-labo-dns-client ping -c 3 -W 2 10.53.0.10 &> /tmp/ping2.log
LOSS=$(grep -oP '\d+(?=% packet loss)' /tmp/ping2.log)
if [ "$LOSS" == "100" ]; then
    echo "OK : isolation br-dns/br-lan respectee (100% perte, comme attendu)"
else
    echo "ATTENTION : perte de $LOSS% au lieu de 100% — l'isolation pourrait etre cassee !"
fi

echo ""
echo "=== Healthcheck termine ==="
