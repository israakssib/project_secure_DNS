#!/bin/bash
# reset-lab.sh — (re)demarre le labo DNS proprement depuis zero
# A lancer a chaque fois apres un redemarrage de la VM, ou si le lab est dans un etat bizarre.
#
# Ce script :
#   1. Detruit l'ancien lab Containerlab s'il existe
#   2. Recree les bridges reseau br-dns et br-lan (ils ne survivent pas a un reboot)
#   3. Redeploie la topologie complete (les IP sont assignees automatiquement)
#
# Usage : sudo ./reset-lab.sh

set -e  # arrete le script a la moindre erreur

# Recuperer le dossier personnel de l'utilisateur qui lance sudo
ORIGINAL_USER="${SUDO_USER:-$USER}"
USER_HOME="$(getent passwd "$ORIGINAL_USER" | cut -d: -f6)"

# Utiliser DNS_PKI_DIR s'il est defini, sinon ~/dns-pki
DNS_PKI_DIR="${DNS_PKI_DIR:-$USER_HOME/dns-pki}"

if [[ "$DNS_PKI_DIR" != /* ]]; then
    echo "ERREUR : DNS_PKI_DIR doit etre un chemin absolu."
    exit 1
fi

export DNS_PKI_DIR

# Verifier les certificats necessaires
if [[ ! -f "$DNS_PKI_DIR/ca/ca.crt" || ! -f "$DNS_PKI_DIR/deploy/dnsdist.crt" ]]; then
    echo "ERREUR : certificats PKI introuvables dans $DNS_PKI_DIR"
    echo "Lance d'abord ./scripts/generate-pki.sh"
    exit 1
fi

TOPO="topologie/topology.yml"

echo "=== 1. Destruction de l'ancien lab (si present) ==="
sudo env DNS_PKI_DIR="$DNS_PKI_DIR" containerlab destroy -t "$TOPO" --cleanup || echo "Rien a detruire, on continue."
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
echo "=== 3. Deploiement de la topologie ==="
sudo env DNS_PKI_DIR="$DNS_PKI_DIR" containerlab deploy -t "$TOPO"
echo ""
echo "=== Termine ! Lance ./healthcheck.sh pour verifier que tout fonctionne. ==="
