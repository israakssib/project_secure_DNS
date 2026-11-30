#!/bin/bash
# run_ecoute_dotdoh.sh — Ecoute (A2) rejouee APRES DoT/DoH. Doit ECHOUER cote client.
C_ATT="clab-dns-lab-attaquant"
C_CLI="clab-dns-lab-client"
CLIENT_IP="10.53.1.100"
DNSDIST_IP="10.53.1.2"
RESOLV_IP="10.53.1.53"
CIBLE="www.entreprise.lab"
CA="+tls-ca=/tmp/ca.crt +tls-hostname=dnsdist.entreprise.lab"

interroger() {
  for n in 1 2 3; do
    docker exec "$C_CLI" kdig +tls $CA "@$DNSDIST_IP" "$CIBLE" A >/dev/null 2>&1 || true
    docker exec "$C_CLI" kdig +https=/dns-query $CA "@$DNSDIST_IP" "$CIBLE" A >/dev/null 2>&1 || true
  done
}

echo "########  ECOUTE APRES DoT/DoH : doit ECHOUER cote client  ########"

echo; echo ">>> 1. br-lan en mode concentrateur :"
bash attaque/prepare_a2.sh br-lan

echo; echo ">>> 2. L'attaquant capture tout br-lan (clair + TLS), 14 s..."
docker exec -d "$C_ATT" sh -c "timeout 14 tcpdump -ni eth2 -w /tmp/lan.pcap 'port 53 or tcp port 853 or tcp port 443' >/dev/null 2>&1"
sleep 2
echo "    le client interroge dnsdist en DoT + DoH..."
interroger
sleep 13

echo; echo ">>> 3. Requetes DU CLIENT ($CLIENT_IP) en clair (doit etre VIDE) :"
docker exec "$C_ATT" sh -c "tcpdump -nr /tmp/lan.pcap 'port 53 and host $CLIENT_IP' 2>/dev/null | grep -i entreprise || echo '   (aucune requete DNS en clair cote client -- invisible)'"

echo; echo ">>> 4. Les requetes du client partent bien en TLS vers dnsdist:853 :"
docker exec "$C_ATT" sh -c "tcpdump -nr /tmp/lan.pcap 'host $CLIENT_IP and tcp port 853' 2>/dev/null | head -n 4"

echo; echo ">>> 5. (observation) le segment INTERNE dnsdist<->resolveur reste en clair :"
echo "        -- attendu : seul client<->dnsdist est chiffre (point d'architecture a discuter)"
docker exec "$C_ATT" sh -c "tcpdump -nr /tmp/lan.pcap 'host $DNSDIST_IP and host $RESOLV_IP and port 53' 2>/dev/null | grep -i entreprise | head -n 3"

echo
echo "=================================================================="
echo "ATTENDU : point 3 VIDE (le client est invisible), point 4 du TLS/853."
echo ">>> ECOUTE DU CLIENT ECHOUEE : DoT/DoH protege la vie privee du client <<<"
echo "=================================================================="
