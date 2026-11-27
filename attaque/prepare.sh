#!/bin/bash
# prepare.sh — prepare l'environnement pour l'attaque A1 — laboratoire isole
# A lancer apres ./reset-lab.sh et ./resolveur/setup.sh
set -e
echo "=== 1. br-dns en mode concentrateur (hub) ==="
for p in $(ls /sys/class/net/br-dns/brif/); do
    sudo bridge link set dev "$p" learning off flood on
done
echo "OK : l'attaquant peut ecouter le reseau br-dns"
echo "=== 2. Delai reseau sur ns1 (fenetre pour l'attaque) ==="
docker exec clab-dns-lab-ns1 tc qdisc replace dev eth1 root netem delay 250ms
echo "OK : ns1 repond avec 250ms de delai"
echo "=== Pret. Lance : bash attaque/run_attaque.sh ==="
