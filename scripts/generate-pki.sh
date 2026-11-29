#!/bin/bash
# Génération de la PKI interne DNS : CA et certificat serveur DNSDist
set -euo pipefail
umask 077

# Dossier de la PKI : DNS_PKI_DIR s'il est defini, sinon ~/dns-pki (comme reset-lab.sh)
DNS_PKI_DIR="${DNS_PKI_DIR:-$HOME/dns-pki}"

command -v openssl >/dev/null 2>&1 || {
    echo "ERREUR : OpenSSL n'est pas installé."
    exit 1
}

CA_DIR="$DNS_PKI_DIR/ca"
SERVER_DIR="$DNS_PKI_DIR/server"
DEPLOY_DIR="$DNS_PKI_DIR/deploy"

mkdir -p "$CA_DIR" "$SERVER_DIR" "$DEPLOY_DIR"
chmod 700 "$CA_DIR" "$SERVER_DIR" "$DEPLOY_DIR"

# 1. Autorité de certification
if [[ ! -f "$CA_DIR/ca.key" && ! -f "$CA_DIR/ca.crt" ]]; then
    echo "=== Création de la CA ==="
    openssl req -x509 -newkey rsa:4096 -sha256 -days 3650 \
        -nodes \
        -keyout "$CA_DIR/ca.key" \
        -out "$CA_DIR/ca.crt" \
        -subj "/C=TN/ST=Tunis/L=Tunis/O=INSAT DNS LAB/OU=DNS Security/CN=INSAT DNS Lab Root CA"
elif [[ ! -f "$CA_DIR/ca.key" || ! -f "$CA_DIR/ca.crt" ]]; then
    echo "ERREUR : ca.key ou ca.crt manque. Vérifiez la CA existante."
    exit 1
else
    echo "CA existante conservée."
fi

# 2. Clé et demande de certificat du serveur DNSDist
if [[ ! -f "$SERVER_DIR/dnsdist.key" ]]; then
    echo "=== Création de la clé DNSDist ==="
    openssl genpkey -algorithm RSA \
        -pkeyopt rsa_keygen_bits:3072 \
        -out "$SERVER_DIR/dnsdist.key"
fi

if [[ ! -f "$SERVER_DIR/dnsdist.csr" ]]; then
    echo "=== Création de la demande de certificat ==="
    openssl req -new \
        -key "$SERVER_DIR/dnsdist.key" \
        -out "$SERVER_DIR/dnsdist.csr" \
        -subj "/C=TN/O=INSAT DNS LAB/OU=DNS Security/CN=dnsdist.entreprise.lab"
fi

# 3. Extensions du certificat : nom du rapport (dns.entreprise.lab, section 4.3),
#    nom historique (dnsdist.entreprise.lab) et adresses IPv4 et IPv6 de dnsdist.
#    Si elles changent, le certificat serveur est re-signe (la CA est conservee).
EXT_ATTENDU='basicConstraints=CA:FALSE
keyUsage=digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
subjectAltName=DNS:dns.entreprise.lab,DNS:dnsdist.entreprise.lab,IP:10.53.1.2,IP:fd00:53:1::2'
if [[ ! -f "$SERVER_DIR/dnsdist.ext" ]] || [[ "$(cat "$SERVER_DIR/dnsdist.ext")" != "$EXT_ATTENDU" ]]; then
    printf '%s\n' "$EXT_ATTENDU" > "$SERVER_DIR/dnsdist.ext"
    if [[ -f "$SERVER_DIR/dnsdist.crt" ]]; then
        echo "=== Noms du certificat mis a jour : re-signature du certificat DNSDist ==="
        rm -f "$SERVER_DIR/dnsdist.crt"
    fi
fi

# 4. Signature du certificat serveur
if [[ ! -f "$SERVER_DIR/dnsdist.crt" ]]; then
    echo "=== Signature du certificat DNSDist ==="
    openssl x509 -req \
        -in "$SERVER_DIR/dnsdist.csr" \
        -CA "$CA_DIR/ca.crt" \
        -CAkey "$CA_DIR/ca.key" \
        -CAcreateserial \
        -out "$SERVER_DIR/dnsdist.crt" \
        -days 825 -sha256 \
        -extfile "$SERVER_DIR/dnsdist.ext"
else
    echo "Certificat serveur existant conservé."
fi

# 5. Déploiement des fichiers utilisés par DNSDist
cp "$SERVER_DIR/dnsdist.crt" "$DEPLOY_DIR/dnsdist.crt"
cp "$SERVER_DIR/dnsdist.key" "$DEPLOY_DIR/dnsdist.key"

chmod 600 "$CA_DIR/ca.key" "$SERVER_DIR/dnsdist.key" "$DEPLOY_DIR/dnsdist.key"
chmod 644 "$CA_DIR/ca.crt" "$SERVER_DIR/dnsdist.crt" "$DEPLOY_DIR/dnsdist.crt"

echo "=== Vérification du certificat ==="
openssl verify -CAfile "$CA_DIR/ca.crt" "$SERVER_DIR/dnsdist.crt"

echo "PKI prête dans : $DNS_PKI_DIR"
