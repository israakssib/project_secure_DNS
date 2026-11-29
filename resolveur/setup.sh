#!/bin/bash
# setup.sh - (re)installe et demarre Unbound dans le conteneur resolveur
# A lancer apres chaque ./reset-lab.sh :  ./resolveur/setup.sh
set -e

C="clab-dns-lab-resolveur"

echo "=== 2. Configuration et root.hints déjà montés ==="
echo "=== Initialisation de l'ancre de confiance DNSSEC ==="
docker exec "$C" mkdir -p /var/lib/unbound
docker exec "$C" unbound-anchor -a /var/lib/unbound/root.key
docker exec "$C" sh -c "touch /var/log/unbound.log"

echo "=== 3. Verification de la configuration ==="
docker exec "$C" unbound-checkconf /etc/unbound/unbound.conf

echo "=== 4. (Re)demarrage d'Unbound ==="
docker exec "$C" sh -c "pkill unbound || true"
sleep 1
docker exec "$C" unbound -c /etc/unbound/unbound.conf
sleep 1

echo "=== 5. Tests ==="
docker exec "$C" netstat -lnup | grep ":53 "
docker exec "$C" unbound-control status | grep -E "version|is running"
R=$(docker exec "$C" dig @127.0.0.1 www.entreprise.lab +short) || true
echo "$R"
[ "$R" = "10.53.0.80" ] || { echo "ERREUR : www.entreprise.lab ne renvoie pas 10.53.0.80"; exit 1; }

echo "=== Resolveur pret sur 10.53.1.53:53 ==="
