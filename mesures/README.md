# Mesures de performance

Ingénieur Attaques et Performance (2/2). Indicateurs du rapport de conception, tableau 5.1.

## Fichiers

- `requetes.txt` : les questions envoyées au résolveur. Le **même** fichier sert avant et après la migration.
- `campagne.sh` : lance toutes les mesures et remplit les CSV.
- `resultats/` : sorties brutes (preuves) et tableaux CSV.

## Ce qui est mesuré

| Indicateur (tableau 5.1) | Outil | Colonne CSV |
|---|---|---|
| Latence cache froid / chaud | kdig, après `unbound-control reload` | `latence.csv` : `latence_ms` |
| Taille des réponses (A, AAAA, MX, DNSKEY, TXT) | kdig | `latence.csv` : `taille_octets` |
| Repli TCP, troncature | kdig | `latence.csv` : `protocole`, `tc` |
| Débit et latence sous charge | dnsperf | `debit.csv` |
| Requêtes par seconde maximales | resperf | `resperf.csv` |

## Protocole

1. Lab démarré depuis le même commit pour toutes les mesures « avant » (commit de référence `ef62f41`, noté dans `conditions.txt`).
2. `client` utilise l'image `dns-lab-client:1`, et `./resolveur/setup.sh` a été lancé.
3. NAT de la VM débranché pendant toute la campagne. Aucune autre charge sur la VM.
4. Pour chaque famille (IPv4 puis IPv6), 5 répétitions :

```bash
./mesures/campagne.sh avant 4 5
./mesures/campagne.sh avant 6 5
```

5. Après DNSSEC (zones signées **et** validation active dans Unbound), mêmes commandes avec `apres_dnssec`, sans changer `requetes.txt` ni les réglages :

```bash
./mesures/campagne.sh apres_dnssec 4 5
./mesures/campagne.sh apres_dnssec 6 5
```

6. Puis la même chose avec le bit DO, pour mesurer la taille des réponses signées et le repli TCP qu'elles provoquent (phase `apres_dnssec_do` dans les CSV) :

```bash
DO=1 ./mesures/campagne.sh apres_dnssec 4 5
DO=1 ./mesures/campagne.sh apres_dnssec 6 5
```

Sans le bit DO, le résolveur valide mais ne renvoie pas les signatures au client : les étapes 5 et « avant » sont donc directement comparables (coût de la validation), et l'étape 6 montre le coût en taille.

7. Après DoT/DoH (E3), le client passe par dnsdist (10.53.1.2 / fd00:53:1::2) et vérifie son certificat avec la CA interne (`/tmp/ca.crt`). Vérifier d'abord que dnsdist écoute (`docker exec clab-dns-lab-dnsdist ss -lnt` doit montrer les ports 853 et 443), puis :

```bash
./mesures/campagne.sh apres_dot 4 5
./mesures/campagne.sh apres_dot 6 5
./mesures/campagne.sh apres_doh 4 5
./mesures/campagne.sh apres_doh 6 5
```

kdig ouvre une nouvelle connexion par requête : en DoT/DoH, sa latence inclut l'ouverture TCP et la négociation TLS 1.3. dnsperf et resperf gardent leurs connexions ouvertes pendant toute la charge.

Chaque campagne écrit ses conditions (commit, vCPU, RAM, noyau, réglages) dans `resultats/<horodatage>_<phase>_ipv<4|6>/conditions.txt`.

## Réglages

Valeurs par défaut : dnsperf 30 s, rampe resperf 30 s, débit maximal tenté 300 000 requêtes/s.
Pour les changer, par exemple : `DUREE=60 QMAX=400000 ./mesures/campagne.sh avant 4 5`.
Si le script affiche « débit max = QMAX », relancer avec un `QMAX` plus grand.
