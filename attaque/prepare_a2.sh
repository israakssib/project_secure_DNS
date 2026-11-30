#!/usr/bin/env bash
# Scénario A2 — préparer br-lan en mode concentrateur (hub).
# Même principe que attaque/prepare.sh (sur br-dns) mais côté br-lan.
set -euo pipefail

BR="${1:-br-lan}"

mapfile -t PORTS < <(ip -o link show master "$BR" 2>/dev/null \
                     | awk -F': ' '{print $2}' | cut -d'@' -f1)

if [ "${#PORTS[@]}" -eq 0 ]; then
  echo "[A2] Aucun port rattaché à « $BR ». Le lab est-il démarré ? (sudo ./reset-lab.sh)" >&2
  exit 1
fi

echo "[A2] Passage de $BR en mode concentrateur :"
for p in "${PORTS[@]}"; do
  sudo bridge link set dev "$p" learning off flood on
  echo "       $p : learning off, flood on"
done
echo "[A2] $BR en mode concentrateur (${#PORTS[@]} ports). L'attaquant voit tout le LAN."
echo "[A2] Pour revenir à l'état normal : relancer sudo ./reset-lab.sh"
