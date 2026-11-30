#!/bin/bash
# run_attaque_dnssec.sh — Attaque A1 rejouee APRES migration DNSSEC. Doit ECHOUER.
C_ATT="clab-dns-lab-attaquant"
C_RES="clab-dns-lab-resolveur"
C_CLI="clab-dns-lab-client"
DNSDIST_IP="10.53.1.2"
CIBLE="www.entreprise.lab"
KDIG_DOT=(kdig +tls +tls-ca=/tmp/ca.crt +tls-hostname=dnsdist.entreprise.lab "@$DNSDIST_IP")

echo "########  A1 APRES DNSSEC : l'attaque doit ECHOUER  ########"

echo; echo ">>> 0. Validation DNSSEC active + tracage des rejets :"
docker exec "$C_RES" unbound-control get_option module-config
docker exec "$C_RES" unbound-control set_option val-log-level: 2 2>/dev/null || true

echo; echo ">>> 1. Preparation (hub br-dns + 250ms sur ns1) :"
bash attaque/prepare.sh

echo; echo ">>> 2. L'attaquant forge en continu (30 s)..."
docker cp attaque/poison.py "$C_ATT":/tmp/poison.py
docker exec -d "$C_ATT" sh -c "timeout 30 python3 -u /tmp/poison.py > /tmp/poison.log 2>&1"
sleep 3

echo; echo ">>> 3. Le client redemande $CIBLE 6 fois (l'attaque joue a chaque fois) :"
for i in 1 2 3 4 5 6; do
  docker exec "$C_RES" unbound-control flush "$CIBLE" >/dev/null 2>&1
  printf '   essai %s : ' "$i"
  docker exec "$C_CLI" "${KDIG_DOT[@]}" "$CIBLE" A +short
  sleep 2
done

echo; echo ">>> 4. L'attaquant a BIEN envoye des fausses reponses :"
docker exec "$C_ATT" sh -c "grep -c 'Fausse reponse envoyee' /tmp/poison.log | sed 's/^/   fausses reponses envoyees : /'; tail -n 3 /tmp/poison.log"

echo; echo ">>> 5. ... mais le resolveur les a REJETEES (validation DNSSEC) :"
docker exec "$C_RES" sh -c "grep -i -E 'validation|lame|bogus' /var/log/unbound.log | tail -n 8 || echo '   (pas de ligne de rejet trouvee)'"

echo; echo ">>> 6. Resultat final cote client (reponse complete, flag 'ad' attendu) :"
docker exec "$C_RES" unbound-control flush "$CIBLE" >/dev/null 2>&1
docker exec "$C_CLI" "${KDIG_DOT[@]}" "$CIBLE" A

echo
echo "=================================================================="
echo "ATTENDU : point 3 renvoie toujours 10.53.0.80 (jamais 10.53.1.66)."
echo "Point 4 : l'attaque a bien tire. Point 5 : rejets DNSSEC."
echo ">>> ATTAQUE A1 ECHOUEE <<<"
echo "=================================================================="
