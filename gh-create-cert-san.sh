#!/usr/bin/env bash

# Detener el script si ocurre cualquier error intermedio

set -e

# 1. Validar argumentos
if [ "$#" -ne 1 ]; then
    echo "❌ Error: Argumentos incorrectos."
    echo "Uso: $0 <server>"
    echo "Ejemplo: $0 www.myserver.com"
    echo "Ejemplo: $0 \$name"
    exit 1
fi

name="$1"
section="server_cert"
in_csr_file_server="./intermediate-ca/csr/$name.csr.pem"
in_conf_file_server="./conf-clients/cert-$name.conf"
in_conf_file_ca="./intermediate-ca/openssl.conf"
out_csr_file_server="./intermediate-ca/certs/$name.cert.pem"

if [ ! -f "$in_csr_file_server" ]; then
    echo "❌ Error: No existe el archivo de CSR para el servidor '$name': '$in_csr_file_server'."
    exit 1
fi

if [ ! -f "$in_conf_file_server" ]; then
    echo "❌ Error: No existe el archivo de configuracion OpenSSL para el servidor '$name': '$in_conf_file_server'."
    exit 1
fi

has_section() {
    local file="$1"
    local section="$2"

    # Buscamos la etiqueta exacta respetando posibles espacios laterales
    grep -q "^[[:space:]]*\[${section}\][[:space:]]*$" "$file"
}

if ! has_section "$in_conf_file_server" "$section"; then
    echo "❌ Error: El archivo base $in_conf_file_server no es válido porque le falta la sección [$section]."
    exit 1
fi

TEMP_FILE=$(mktemp -t openssl_merge)

./gh-merge-configs.sh "$in_conf_file_ca" "$in_conf_file_server" > "$TEMP_FILE"

openssl ca -config "$TEMP_FILE" \
  -extensions server_cert -days 36500 -notext -md sha256 \
  -in "$in_csr_file_server" \
  -out "$out_csr_file_server"

rm -f "$TEMP_FILE"

echo "================================================="