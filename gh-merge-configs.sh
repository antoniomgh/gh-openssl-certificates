#!/usr/bin/env bash

set -e

# 1. Validar argumentos
if [ "$#" -ne 2 ]; then
    echo "❌ Error: Argumentos incorrectos."
    echo "Uso: $0 <base.cnf> <especifico.cnf>"
    echo "Ejemplo: $0 base.cnf proxy.cnf"
    exit 1
fi

BASE_CONF="$1"
SPECIFIC_CONF="$2"

if [ ! -f "$BASE_CONF" ] || [ ! -f "$SPECIFIC_CONF" ]; then
    echo "❌ Error: Uno o ambos archivos no existen."
    exit 1
fi

# ---------------------------------------------------------------------
# DETECCIÓN AUTOMÁTICA DE SECCIONES (Compatible con macOS)
# ---------------------------------------------------------------------
# Busca líneas que empiecen por [ y terminen por ] eliminando los corchetes
SECTIONS=($(awk -F'[][]' '/^[[:space:]]*\[.*\][[:space:]]*$/ {print $2}' "$SPECIFIC_CONF"))

# Creamos el entorno temporal de trabajo
TEMP_MERGED=$(mktemp -t openssl_merge)
cat "$BASE_CONF" > "$TEMP_MERGED"

# ---------------------------------------------------------------------
# BUCLE DE FUSIÓN (Sintaxis estricta para macOS sed)
# ---------------------------------------------------------------------
for section in "${SECTIONS[@]}"; do

    # Comprobamos si la sección ya existe en el archivo base
    if grep -q "^[[:space:]]*\[${section}\][[:space:]]*$" "$TEMP_MERGED"; then

        # SINTAXIS MAC: Borra desde [seccion] hasta la línea anterior a la siguiente [seccion]
        # Si es la última sección del archivo, borra hasta el final ($).
        TEMP_DELETE=$(mktemp -t openssl_delete)
        sed -E "/^[[:space:]]*\[${section}\]/,/^[[:space:]]*\[/{
            /^[[:space:]]*\[${section}\]/d;
            /^[[:space:]]*\[/!d;
        }" "$TEMP_MERGED" > "$TEMP_DELETE"
        cat "$TEMP_DELETE" > "$TEMP_MERGED"
        rm -f "$TEMP_DELETE"
    fi

    # SINTAXIS MAC: Extraemos la sección del archivo específico
    # Imprime desde [seccion] hasta la siguiente [ o fin de archivo, y limpia la marca de cierre
    TEMP_EXTRACT=$(mktemp -t openssl_extract)
    sed -n "/^[[:space:]]*\[${section}\]/,/^[[:space:]]*\[/p" "$SPECIFIC_CONF" > "$TEMP_EXTRACT"

# Si la sección extraída coincide con el inicio de otra, le quitamos la última línea
    if [ $(tail -n 1 "$TEMP_EXTRACT" | grep -c "^[[:space:]]*\[") -ne 0 ]; then
        sed -i "" '$d' "$TEMP_EXTRACT"
    fi

    # ---------------------------------------------------------------------
    # NUEVO: Limpieza de líneas en blanco al principio y al final (Compatible con Mac)
    # ---------------------------------------------------------------------
    TEMP_CLEAN=$(mktemp -t openssl_clean)
    awk '
        # Se salta las líneas vacías del principio
        !NF && !inside {next}
        # En cuanto encuentra texto, activa la bandera
        {inside=1; buffer=buffer $0 "\n"}
        # Si encuentra texto con contenido, actualiza el fin del bloque válido
        NF {last_content=length(buffer)}
        # Al terminar, imprime solo hasta el último contenido válido (eliminando vacías del final)
        END {if(last_content) printf "%s", substr(buffer, 1, last_content)}
    ' "$TEMP_EXTRACT" > "$TEMP_CLEAN"

    # Inyectamos UN ÚNICO salto de línea de separación y la sección limpia
    echo "" >> "$TEMP_MERGED"
    cat "$TEMP_CLEAN" >> "$TEMP_MERGED"

    # Limpieza de temporales del ciclo
    rm -f "$TEMP_EXTRACT"
    rm -f "$TEMP_CLEAN"
done

# ---------------------------------------------------------------------
# SALIDA
# ---------------------------------------------------------------------
# Escupimos el resultado limpio por pantalla para OpenSSL
cat "$TEMP_MERGED"

# Limpieza final
rm -f "$TEMP_MERGED"