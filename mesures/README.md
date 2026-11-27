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

1. Lab démarré depuis le même commit pour toutes les mesures « avant » (tag `avant-migration`).
2. `client` utilise l'image `dns-lab-client:1`, et `./resolveur/setup.sh` a été lancé.
3. NAT de la VM débranché pendant toute la campagne. Aucune autre charge sur la VM.
4. Pour chaque famille (IPv4 puis IPv6), 5 répétitions :

```bash
./mesures/campagne.sh avant 4 5
./mesures/campagne.sh avant 6 5
```

5. Après la migration, mêmes commandes avec `apres`, sans changer `requetes.txt` ni les réglages.

Chaque campagne écrit ses conditions (commit, vCPU, RAM, noyau, réglages) dans `resultats/<horodatage>_<phase>_ipv<4|6>/conditions.txt`.

## Réglages

Valeurs par défaut : dnsperf 30 s, rampe resperf 30 s, débit maximal tenté 300 000 requêtes/s.
Pour les changer, par exemple : `DUREE=60 QMAX=400000 ./mesures/campagne.sh avant 4 5`.
Si le script affiche « débit max = QMAX », relancer avec un `QMAX` plus grand.

## À compléter

- Ajouter `gros.entreprise.lab TXT` à `requetes.txt` dès que l'enregistrement existe dans la zone (rapport, tableau 4.1). Il sert à observer la troncature et le repli TCP.
