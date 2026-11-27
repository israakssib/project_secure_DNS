# Projet 5 — Securisation et performance du systeme de noms (DNS -> DNSSEC + DoT/DoH

INSAT — Travaux pratiques Reseaux IP

## Demarrage rapide du labo

A chaque fois que tu cherches a travailler sur le lab (nouveau clone du repo, VM redemarree, ou lab dans un etat bizarre) :

```bash
cd ~/labo-dns
docker build -t dns-lab-bind:1 docker/
docker build -t dns-lab-resolver:1 docker/resolveur
docker build -t dns-lab-attacker:1 docker/attaquant
docker build -t dns-lab-dnsdist:1 docker/dnsdist
./reset-lab.sh
./healthcheck.sh
```

`reset-lab.sh` recree automatiquement :
- les bridges reseau `br-dns` et `br-lan` (ils ne survivent pas a un redemarrage de VM, c'est normal)
- les 7 conteneurs de la topologie, avec leurs adresses IP assignees automatiquement

`healthcheck.sh` verifie ensuite que tout fonctionne (adressage, connectivite, isolation reseau).

**Important** : il n'y a rien d'autre a faire a la main pour demarrer le lab. Si `containerlab deploy` seul renvoie une erreur `Bridge "br-dns" referenced in topology but does not exist`, c'est que tu as lance `containerlab deploy` directement sans passer par `./reset-lab.sh` — relance avec le script.

## Structure du repo

- `conception/` — dossier de conception (Phase 1)
- `topologie/` — fichier `topology.yml` et definition du lab Containerlab
- `mesures/` — resultats de mesures de performance (dnsperf/resperf, captures Wireshark)
- `preuves/` — captures d'ecran et preuves de validation des tests
- `reset-lab.sh` — redemarre le lab proprement depuis zero
- `healthcheck.sh` — verifie que le lab fonctionne correctement


## Workflow Git

Chaque membre travaille sur sa propre branche (`feature/nom-de-la-tache`), pousse son travail, puis ouvre une Pull Request vers `main`. Le chef de projet relit et merge.
