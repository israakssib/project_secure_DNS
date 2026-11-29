
## Attaque A1 — preuve de la course DNS (dns.id == 0x94a6)

| Paquet | Temps | Source | Réponse | TTL |
|---|---|---|---|---|
| #8  | 2.92s | 10.53.0.31 (usurpé) | www.entreprise.lab -> 10.53.1.66 | 86400 |
| #10 | 3.11s | 10.53.0.31 (réel, +250ms de délai) | www.entreprise.lab -> 10.53.0.80 | 3600 |
| #11 | 3.11s | ICMP Port Unreachable (résolveur -> ns1) | - | - |

La fausse réponse arrive avant la vraie (ns1 ralenti de 250ms par `prepare.sh`), avec un TTL
anormalement long (86400s). Le résolveur accepte la première réponse reçue avec le bon ID de
transaction et ferme le port UDP éphémère associé. La vraie réponse de ns1, arrivée trop tard,
déclenche une erreur ICMP "Port unreachable" côté résolveur — preuve que la vraie réponse a
été rejetée. Captures : preuves/attaque_A1_fausse_reponse_ttl86400.png,
preuves/attaque_A1_vraie_reponse_ttl3600.png.

## Observations complémentaires

- L'enregistrement AAAA (IPv6, fd00:53::80) n'est jamais falsifié : poison.py filtre
  uniquement les requêtes de type A (qtype == 1), laissant IPv6 intact dans ce scénario.
- Une première tentative d'attaque (captures attaque_brdns.pcapng / attaque_brlan.pcapng)
  a échoué : l'attaquant n'a pas eu le temps de se mettre à l'écoute avant que la requête
  du client ne soit émise, montrant que la réussite de la course dépend du timing
  (fenêtre de 250ms introduite par prepare.sh) et n'est pas garantie à 100%.
