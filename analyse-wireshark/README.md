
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

## Captures en clair (avant migration)

Convention de nommage : `<scenario>_<segment_reseau>.pcap`, ou `<segment_reseau>` est
`dns` (bridge br-dns, cote serveurs faisant autorite) ou `lan` (bridge br-lan, cote client/resolveur).
Format pcap classique (capture via tcpdump sur l'interface du bridge hote).

| Fichier | Contenu |
|---|---|
| `resolution_normale_lan.pcap` | Requete client -> resolveur en cache chaud, reponse directe depuis le cache. |
| `resolution_cache_totalement_froid_dns.pcap` | Cache resolveur entierement vide (`unbound-control flush_zone .`) : montre la chaine racine (10.53.0.10) -> tld -> ns1 (10.53.0.31), cote br-dns. |
| `resolution_cache_totalement_froid_lan.pcap` | Meme resolution a cache froid, vue cote br-lan (requete initiale du client). |
| `attaque_brdns.pcap` / `attaque_brlan.pcap` | Premiere tentative de l'attaque A1, echouee (timing insuffisant pour l'attaquant). |
| `attaque_brdns_v2.pcap` / `attaque_brlan_v2.pcap` | Tentative reussie de l'attaque A1 : course DNS gagnee par la fausse reponse (dns.id 0x94a6), voir tableau ci-dessus. |

Toutes les captures ci-dessus sont en clair (pas de DNSSEC ni DoT/DoH), preuve que le trafic
est entierement lisible/interceptable avant migration.

## Attaque A1 rejouée après migration DNSSEC — echec confirme

Apres activation de la validation DNSSEC sur le resolveur, l'attaque A1 a ete rejouee avec
`poison.py` lance manuellement (preuve que l'attaquant forge bien des reponses, logs
`[+] Fausse reponse envoyee` presents). Resultat : le client conserve l'adresse legitime
(10.53.0.80, flag `ad` present dans la reponse dig).

Log Unbound (`unbound_log_dnssec_lame.log`) : la fausse reponse est categorisee
`DNSSEC LAME` (reponse pretendant faire autorite sur une zone signee sans RRSIG valide),
rejetee immediatement, et le resolveur reessaie aupres du meme serveur jusqu'a obtenir
une reponse correctement signee (`query response was ANSWER`), validee avec succes.

Ceci demontre que la migration DNSSEC bloque effectivement l'attaque A1, contrairement
a l'etat initial (voir captures avant-migration/).

## Captures d'ecran Wireshark — apres migration DNSSEC

| Capture | Fichier source | Ce qu'elle montre |
|---|---|---|
| `preuves/apres_dnssec_flag_ad.png` | resolution_dnssec_lan.pcap | Flag AD (Authenticated Data) active sur la reponse resolveur -> client, preuve de validation DNSSEC reussie. |
| `preuves/apres_dnssec_rrsig.png` | resolution_dnssec_dns.pcap | Enregistrement RRSIG recu par le resolveur (signature de la zone racine). |
| `preuves/apres_dnssec_dnskey_ds.png` | resolution_dnssec_dns.pcap | Enregistrement DS dans la delegation TLD -> ns1.entreprise.lab, chainon de la chaine de confiance DNSSEC. |

La chaine de validation complete est donc visible : signatures et enregistrements de
confiance recus et verifies par le resolveur (RRSIG/DS), resultant en un flag AD positif
renvoye au client. Le rejeu de l'attaque A1 apres cette migration est documente dans
`analyse-wireshark/captures/apres-migration/unbound_log_dnssec_lame.log` : la fausse
reponse de l'attaquant est categorisee "DNSSEC LAME" et rejetee par le resolveur.
