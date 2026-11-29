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

## PKI et chiffrement DNS (DoT/DoH)

### 1. Gestion de la PKI

La PKI interne est stockée en dehors du dépôt Git, dans le répertoire `$HOME/dns-pki`, afin de protéger les clés privées.

Avant de démarrer ou de réinitialiser le laboratoire, définir la variable d'environnement `DNS_PKI_DIR` dans le terminal utilisé :

```bash
export DNS_PKI_DIR="$HOME/dns-pki"
```

Générer ou vérifier les certificats :

```bash
./scripts/generate-pki.sh
```

Le script génère ou conserve :
- La clé privée et le certificat de l'autorité de certification (CA).
- La clé privée et le certificat serveur de DNSDist.
- Les fichiers de déploiement utilisés par DNSDist.

Les fichiers sont organisés comme suit :

```text
$DNS_PKI_DIR/
├── ca/
│   ├── ca.key
│   ├── ca.crt
│   └── ca.srl
├── server/
│   ├── dnsdist.key
│   ├── dnsdist.csr
│   ├── dnsdist.ext
│   └── dnsdist.crt
└── deploy/
    ├── dnsdist.crt
    └── dnsdist.key
```

### 2. Configuration DNSDist

DNSDist est placé devant Unbound et joue le rôle de point d'entrée sécurisé pour les clients DNS.

Il reçoit les requêtes DNS classiques et les requêtes chiffrées, puis les transmet au résolveur Unbound.

Les services configurés sont :
- DNS classique : port 53.
- DNS over TLS (DoT) : port TCP 853.
- DNS over HTTPS (DoH) : port TCP 443, chemin `/dns-query`.

Les services DoT et DoH utilisent le certificat serveur signé par notre CA interne.

La configuration prend également en charge IPv4 et IPv6.

###### 3. Déploiement et vérification

La variable `DNS_PKI_DIR` doit être définie dans le même terminal avant le déploiement du laboratoire, car la topologie monte les certificats depuis ce répertoire.

```bash
export DNS_PKI_DIR="$HOME/dns-pki"
./scripts/generate-pki.sh
./reset-lab.sh
```

Le certificat de la CA est monté dans le conteneur client à l'emplacement `/tmp/ca.crt`. Il permet au client de vérifier le certificat présenté par DNSDist.

Sans `DNS_PKI_DIR`, les deux scripts utilisent `~/dns-pki`. Le certificat de DNSDist couvre `dns.entreprise.lab`, `dnsdist.entreprise.lab`, 10.53.1.2 et fd00:53:1::2. Après une mise à jour du dépôt, relancer `./scripts/generate-pki.sh` : il re-signe le certificat si ses noms ont changé, sans toucher à la CA.

À l'état E3, Unbound n'accepte plus que DNSDist : une requête envoyée directement à 10.53.1.53 depuis le client reçoit REFUSED. Passer par DoT ou DoH.

**Sécurité :** les clés privées (`ca.key` et `dnsdist.key`) restent en dehors du dépôt Git et ne doivent jamais être versionnées.
