#!/bin/bash
# reset-lab.sh — (re)demarre le labo DNS proprement depuis zero
# A lancer a chaque fois apres un redemarrage de la VM, ou si le lab est dans un etat bizarre.
#
# Ce script :
#   1. Detruit l'ancien lab Containerlab s'il existe
#   2. Recree les bridges reseau br-dns et br-lan (ils ne survivent pas a un reboot)
#   3. Construit l'image BIND (dns-lab-bind:1)
#   4. Redeploie la topologie complete (IP assignees par la topologie)
#   5. Lance BIND sur racine, tld et ns1
#
# Usage : sudo ./reset-lab.sh

set -e  # arrete le script a la moindre erreur

TOPO="topologie/topology.yml"

echo "=== 1. Destruction de l'ancien lab (si present) ==="
sudo containerlab destroy -t "$TOPO" --cleanup || echo "Rien a detruire, on continue."

echo ""
echo "=== 2. Recreation des bridges br-dns et br-lan ==="
for BR in br-dns br-lan; do
    if ip link show "$BR" &> /dev/null; then
        echo "Le bridge $BR existe deja, on le garde."
    else
        sudo ip link add name "$BR" type bridge
        sudo ip link set "$BR" up
        echo "Bridge $BR cree et active."
    fi
done

echo ""
echo "=== 3. Construction de l'image BIND (dns-lab-bind:1) ==="
docker build -t dns-lab-bind:1 docker/

echo ""
echo "=== 4. Deploiement de la topologie ==="
sudo containerlab deploy -t "$TOPO"

echo ""

echo ""
echo "=== Termine ! Lance ./healthcheck.sh pour verifier que tout fonctionne. ==="
