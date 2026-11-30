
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
`analyse-wireshark/captures/apres-migration-dnssec/unbound_log_dnssec_lame.log` : la fausse
reponse de l'attaquant est categorisee "DNSSEC LAME" et rejetee par le resolveur.

## Captures d'ecran Wireshark — apres migration DoT/DoH (TLS 1.3 via dnsdist)

| Capture | Fichier source | Ce qu'elle montre |
|---|---|---|
| `preuves/apres_dotdoh_clair_lisible.png` | clair_via_dnsdist.pcap | Requete DNS en clair, pour comparaison : www.entreprise.lab parfaitement lisible avant chiffrement. |
| `preuves/apres_dotdoh_sni_clientHello.png` | dot_handshake.pcap | Extension server_name du Client Hello TLS : le nom dnsdist.entreprise.lab reste visible en clair malgre le chiffrement DoT. |
| `preuves/apres_dotdoh_aucun_dns_visible.png` | dot_handshake.pcap | Filtre `dns && ip.addr == 10.53.1.100` : aucun paquet DNS visible entre le client et dnsdist, confirmant que tout le trafic est chiffre sur ce segment. |

Remarque : la connexion negociee utilise TLS 1.3 (visible dans le Server Hello,
supported_versions). Avec TLS 1.3, le certificat du serveur est lui-meme chiffre des
l'echange de cles (contrairement a TLS 1.2 ou il apparait en clair dans un message
Certificate distinct) : il n'a donc pas ete possible de capturer le certificat en clair
dans Wireshark, ce qui constitue en soi une preuve supplementaire du niveau de
confidentialite apporte par cette migration.

Le trafic DoH (port 443) presente le meme comportement de chiffrement (ClientHello/
ServerHello observes, aucune requete DNS en clair), capture : doh_handshake.pcap.

Le trafic en clair entre dnsdist et le resolveur (10.53.1.2 <-> 10.53.1.53) reste
visible, ce qui est attendu : seul le segment client <-> dnsdist est chiffre dans
cette architecture.

## Rejeu automatise (run_attaque_dnssec.sh / run_ecoute_dotdoh.sh)

A1 : 6 requetes client successives pendant l'attaque, toutes resolues en 10.53.0.80
avec flag ad confirme (observe en clair sur le segment interne dnsdist<->resolveur ;
le segment client<->dnsdist reste chiffre par DoT). Attaque confirmee echouee.
Ecoute DoT/DoH : aucune requete DNS en clair cote client (10.53.1.100), uniquement
du TLS (Client Hello avec SNI=dnsdist.entreprise.lab) vers dnsdist:853. Ecoute
confirmee echouee.
Captures : attaque_servfail_brdns.pcap, attaque_servfail_brlan.pcap, ecoute_dotdoh.pcap.
