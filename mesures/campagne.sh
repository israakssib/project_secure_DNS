#!/bin/bash
# =============================================================================
# campagne.sh - campagne de mesures DNS du projet 5
# Ingenieur Attaques et Performance (2/2) - rapport de conception, tableau 5.1
#
# Usage (depuis la racine du depot, lab demarre) :
#     ./mesures/campagne.sh <avant|apres_dnssec|apres_dot|apres_doh> <4|6> [repetitions]
#     exemple : ./mesures/campagne.sh avant 4 5
#     DO=1 ./mesures/campagne.sh apres_dnssec 4 5   (bit DO : reponses avec signatures)
#     ./mesures/campagne.sh apres_dot 4 5           (DoT via dnsdist, port 853)
#     ./mesures/campagne.sh apres_doh 4 5           (DoH via dnsdist, port 443)
#
# Pour chaque repetition, le script mesure :
#   1. la latence cache froid / cache chaud (kdig), la taille des reponses,
#      le protocole (UDP/TCP) et la troncature (bit TC)
#   2. le debit et la latence sous charge (dnsperf, cache chaud)
#   3. le debit maximal (resperf)
#
# Resultats :
#   mesures/resultats/<horodatage>_<phase>_ipv<4|6>/   sorties brutes (preuves)
#   mesures/resultats/latence.csv, debit.csv, resperf.csv  (une ligne par mesure)
#
# Avant de lancer : NAT de la VM debranche, client = image dns-lab-client:1,
# et ./resolveur/setup.sh deja execute.
# =============================================================================
set -u

PHASE="${1:-}"; IPV="${2:-}"; RUNS="${3:-5}"
USAGE="Usage : [DO=1] $0 <avant|apres_dnssec|apres_dot|apres_doh> <4|6> [repetitions]"
case "$PHASE" in avant|apres_dnssec|apres_dot|apres_doh) ;; *) echo "$USAGE"; exit 1 ;; esac
case "$IPV" in
  4) SRV="10.53.1.53";    DNSDIST="10.53.1.2" ;;
  6) SRV="fd00:53:1::53"; DNSDIST="fd00:53:1::2" ;;
  *) echo "$USAGE"; exit 1 ;;
esac

# Transport : UDP direct vers Unbound (avant, apres_dnssec) ou chiffre via dnsdist (E3).
# Le client verifie le certificat de dnsdist avec la CA interne (/tmp/ca.crt).
TLS_VERIF="+tls-ca=/tmp/ca.crt +tls-hostname=dnsdist.entreprise.lab"
case "$PHASE" in
  apres_dot) SRV="$DNSDIST"; TOPT="+tls $TLS_VERIF";   PMODE="-m dot"; RMODE="-M dot"
             TRANSPORT="DoT via dnsdist (port 853)" ;;
  apres_doh) SRV="$DNSDIST"; TOPT="+https $TLS_VERIF"; PMODE="-m doh"; RMODE="-M doh"
             TRANSPORT="DoH via dnsdist (port 443, /dns-query)" ;;
  *)         TOPT=""; PMODE=""; RMODE=""
             TRANSPORT="UDP, directement vers Unbound" ;;
esac

# Reglages (modifiables, ex. : DUREE=60 ./mesures/campagne.sh avant 4)
DUREE="${DUREE:-30}"      # duree d'un run dnsperf (s)
RAMPE="${RAMPE:-30}"      # duree de la rampe resperf (s)
QMAX="${QMAX:-300000}"    # debit maximal tente par resperf (requetes/s)
DO="${DO:-0}"             # 1 = bit DO (DNSSEC OK) : le resolveur renvoie aussi les signatures
if [ "$DO" = "1" ]; then
  KOPT="+dnssec"; POPT="-D"; PHASE="${PHASE}_do"   # ex. : phase "apres_dnssec_do" dans les CSV
else
  KOPT=""; POPT=""
fi

# Commandes vers les conteneurs (a ne changer que pour tester hors du lab)
CLIENT="${CLIENT-docker exec clab-dns-lab-client}"
UCTL="${UCTL:-docker exec clab-dns-lab-resolveur unbound-control}"
CP_DEST="${CP_DEST:-clab-dns-lab-client:/tmp}"   # "aucun" = pas de docker cp
DIR_CLIENT="${DIR_CLIENT:-/tmp}"                  # dossier des fichiers dans le client
REQ="mesures/requetes.txt"

[ -f "$REQ" ] || { echo "$REQ introuvable : lance le script depuis la racine du depot."; exit 1; }

HORO=$(date +%Y-%m-%d_%H%M%S)
OUT="mesures/resultats/${HORO}_${PHASE}_ipv${IPV}"
mkdir -p "$OUT"

# --- 0. Conditions de mesure (a citer dans le rapport) -----------------------
{
  echo "date        : $(date)"
  echo "phase       : $PHASE   famille : IPv$IPV   serveur interroge : $SRV"
  echo "transport   : $TRANSPORT"
  echo "commit      : $(git rev-parse --short HEAD 2>/dev/null)"
  echo "repetitions : $RUNS   dnsperf : ${DUREE} s   resperf : rampe ${RAMPE} s, max ${QMAX} req/s"
  echo "bit DO      : $([ "$DO" = "1" ] && echo oui || echo non)"
  echo "VM          : $(nproc) vCPU, $(free -h | awk '/Mem:/{print $2}') de RAM, noyau $(uname -r)"
  echo "docker      : $(docker --version 2>/dev/null)"
  echo "requetes    : $(paste -sd ' ' "$REQ")"
} > "$OUT/conditions.txt"
cat "$OUT/conditions.txt"

# Verification : le resolveur doit repondre avant de mesurer quoi que ce soit
TEST=$($CLIENT kdig @"$SRV" www.entreprise.lab A +short +timeout=2 +retry=1 $TOPT </dev/null 2>&1)
if ! echo "$TEST" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$'; then
  echo ""
  echo "ERREUR : le resolveur $SRV ne repond pas (reponse : $TEST)."
  echo "Lance d'abord ./resolveur/setup.sh et verifie qu'il se termine sans erreur."
  [ -n "$TOPT" ] && echo "En DoT/DoH, verifie aussi que dnsdist ecoute : docker exec clab-dns-lab-dnsdist ss -lnt"
  rm -rf "$OUT"; rmdir mesures/resultats 2>/dev/null
  exit 1
fi
echo "Resolveur OK : www.entreprise.lab -> $TEST"

CSV_LAT="mesures/resultats/latence.csv"
CSV_DEB="mesures/resultats/debit.csv"
CSV_RES="mesures/resultats/resperf.csv"
[ -f "$CSV_LAT" ] || echo "horodatage,phase,ipv,run,nom,type,cache,latence_ms,taille_octets,protocole,tc" > "$CSV_LAT"
[ -f "$CSV_DEB" ] || echo "horodatage,phase,ipv,run,duree_s,envoyees,terminees,perdues,qps,latence_moy_ms" > "$CSV_DEB"
[ -f "$CSV_RES" ] || echo "horodatage,phase,ipv,run,rampe_s,qmax,debit_max_qps,perte_au_max" > "$CSV_RES"

# Fichier pour resperf : resperf ne reboucle pas, il lui faut assez de lignes
# pour toute la rampe (QMAX x RAMPE / 2) plus le palier final.
NB=$(( QMAX * RAMPE / 2 + QMAX * 3 ))
awk -v n="$NB" 'NF{a[++k]=$0} END{i=0; while(i<n) for(j=1;j<=k && i<n;j++){print a[j]; i++}}' \
    "$REQ" > /tmp/requetes_resperf.txt
if [ "$CP_DEST" != "aucun" ]; then
  docker cp "$REQ" "$CP_DEST/requetes.txt" >/dev/null
  docker cp /tmp/requetes_resperf.txt "$CP_DEST/requetes_resperf.txt" >/dev/null
fi

# --- Repetitions -------------------------------------------------------------
for RUN in $(seq 1 "$RUNS"); do
  echo ""
  echo "=== Repetition $RUN / $RUNS ==="

  # 1. Latence cache froid / cache chaud, pour chaque question du fichier
  while read -r NOM TYPE; do
    [ -z "$NOM" ] && continue
    $UCTL reload </dev/null >/dev/null                   # vide le cache
    for CACHE in froid chaud; do
      SORTIE=$($CLIENT kdig @"$SRV" "$NOM" "$TYPE" $TOPT $KOPT </dev/null 2>&1)
      echo "$SORTIE" >> "$OUT/kdig_run${RUN}.txt"
      LAT=$(echo "$SORTIE"    | sed -n 's/.*) in \([0-9.]*\) ms.*/\1/p'   | tail -n 1)
      TAILLE=$(echo "$SORTIE" | sed -n 's/^;; Received \([0-9]*\) B.*/\1/p' | tail -n 1)
      PROTO=$(echo "$SORTIE"  | sed -n 's/.*(\(UDP\|TCP\|TLS\|HTTPS\)) in.*/\1/p' | tail -n 1)
      if echo "$SORTIE" | grep -q '^;; Flags:.* tc'; then TC=oui; else TC=non; fi
      echo "$HORO,$PHASE,$IPV,$RUN,$NOM,$TYPE,$CACHE,$LAT,$TAILLE,$PROTO,$TC" >> "$CSV_LAT"
    done
  done < "$REQ"
  echo "kdig    : latences froid/chaud enregistrees"

  # 2. Debit et latence sous charge (dnsperf, cache chaud)
  F="$OUT/dnsperf_run${RUN}.txt"
  $CLIENT dnsperf -s "$SRV" $PMODE -d "$DIR_CLIENT/requetes.txt" -l "$DUREE" $POPT </dev/null > "$F" 2>&1
  ENV=$(awk '/Queries sent:/{print $3}' "$F")
  FIN=$(awk '/Queries completed:/{print $3}' "$F")
  PER=$(awk '/Queries lost:/{print $3}' "$F")
  QPS=$(awk '/Queries per second:/{printf "%.0f", $4}' "$F")
  # En DoT/DoH, dnsperf affiche aussi la latence d'ouverture des connexions : ne garder que la premiere (requetes)
  LMS=$(awk '/Average Latency/{printf "%.3f", $4*1000; exit}' "$F")
  echo "$HORO,$PHASE,$IPV,$RUN,$DUREE,$ENV,$FIN,$PER,$QPS,$LMS" >> "$CSV_DEB"
  echo "dnsperf : $QPS req/s, latence moyenne $LMS ms, perdues $PER"

  # 3. Debit maximal (resperf)
  F="$OUT/resperf_run${RUN}.txt"
  $CLIENT resperf -s "$SRV" $RMODE -d "$DIR_CLIENT/requetes_resperf.txt" -m "$QMAX" -r "$RAMPE" -c 2 -t 2 $POPT \
      </dev/null > "$F" 2>&1
  MAX=$(awk '/Maximum throughput:/{printf "%.0f", $3}' "$F")
  PERTE=$(awk '/Lost at that point:/{print $5}' "$F")
  echo "$HORO,$PHASE,$IPV,$RUN,$RAMPE,$QMAX,$MAX,$PERTE" >> "$CSV_RES"
  echo "resperf : debit max $MAX req/s (pertes a ce point : $PERTE)"
  if [ -n "$MAX" ] && [ "$MAX" -ge "$QMAX" ]; then
    echo "  ATTENTION : debit max = QMAX ($QMAX). Le resolveur peut faire plus : relance avec un QMAX plus grand."
  fi

  # Statistiques d'Unbound a la fin de la repetition
  $UCTL stats_noreset </dev/null > "$OUT/unbound_stats_run${RUN}.txt" 2>&1
done

# --- Resume de cette campagne ------------------------------------------------
echo ""
echo "=== Resume (moyennes sur $RUNS repetitions, IPv$IPV, $PHASE) ==="
awk -F, -v h="$HORO" '$1==h && $7=="froid"{s+=$8;n++} END{if(n) printf "latence cache froid : %.2f ms (%d mesures)\n", s/n, n}' "$CSV_LAT"
awk -F, -v h="$HORO" '$1==h && $7=="chaud"{s+=$8;n++} END{if(n) printf "latence cache chaud : %.2f ms (%d mesures)\n", s/n, n}' "$CSV_LAT"
awk -F, -v h="$HORO" '$1==h{q+=$9;l+=$10;n++} END{if(n) printf "dnsperf             : %.0f req/s, latence moyenne %.3f ms\n", q/n, l/n}' "$CSV_DEB"
awk -F, -v h="$HORO" '$1==h{m+=$7;n++} END{if(n) printf "resperf             : debit max moyen %.0f req/s\n", m/n}' "$CSV_RES"
echo ""
echo "Sorties brutes : $OUT"
echo "Tableaux CSV   : mesures/resultats/{latence,debit,resperf}.csv"
