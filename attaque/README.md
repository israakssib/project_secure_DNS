# Attaque A1 — Usurpation DNS et empoisonnement de cache

Partie "Attaques et Performance". Laboratoire isole uniquement.

## Fichiers
- poison.py       : script scapy, se fait passer pour ns1 et forge une fausse reponse.
- prepare.sh      : prepare l'environnement (mode hub sur br-dns + delai sur ns1).
- run_attaque.sh  : demo complete (avant / attaque / apres + journal).

## Prerequis (le labo tourne et le resolveur repond)
    sudo ./reset-lab.sh
    ./resolveur/setup.sh

## Lancer l'attaque
    bash attaque/prepare.sh
    bash attaque/run_attaque.sh

Resultat attendu (etat E0, non securise) :
- avant : www.entreprise.lab -> 10.53.0.80 (vraie adresse)
- apres : www.entreprise.lab -> 10.53.1.66 (machine attaquant)

## Apres migration DNSSEC
Rejouer run_attaque.sh : l'attaque echoue (fausse reponse sans signature valide).
