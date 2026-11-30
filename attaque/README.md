# Attaque A1 — Usurpation DNS et empoisonnement de cache

Partie "Attaques et Performance". Laboratoire isole uniquement.

## Fichiers
- poison.py             : script scapy, se fait passer pour ns1 et forge une fausse reponse.
- prepare.sh            : mode hub sur br-dns + delai 250ms sur ns1 (pour A1).
- prepare_a2.sh         : mode hub sur br-lan (pour l'ecoute cote clients).
- run_attaque.sh        : demo A1 en etat E0 (avant / attaque / apres + journal).
- run_attaque_dnssec.sh : rejoue A1 apres migration DNSSEC (doit echouer).
- run_ecoute_dotdoh.sh  : ecoute du client apres migration DoT/DoH (doit echouer).

## Prerequis (le labo tourne et le resolveur repond)
    sudo ./reset-lab.sh
    ./resolveur/setup.sh

## A1 avant migration (etat E0, non securise)
    bash attaque/prepare.sh
    bash attaque/run_attaque.sh
Resultat : avant -> 10.53.0.80 (vraie adresse), apres -> 10.53.1.66 (attaquant).

## Apres migration (les attaques doivent echouer)
    bash attaque/run_attaque_dnssec.sh    # A1 contre DNSSEC
    bash attaque/run_ecoute_dotdoh.sh     # ecoute contre DoT/DoH

Resultat :
- A1 : le resolveur rejette la fausse reponse (no signatures) et renvoie SERVFAIL ;
  la fausse adresse 10.53.1.66 ne passe jamais.
- Ecoute : cote client (10.53.1.100) aucune requete en clair, uniquement du TLS
  vers dnsdist:853. Le saut interne dnsdist->resolveur reste en clair (attendu).

Sorties dans preuves/ : A1_apres_dnssec.txt, A2_apres_dotdoh.txt
