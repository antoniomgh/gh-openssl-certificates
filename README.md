# OpenSSL CA Tutorial

## Overview

**Referencia:** https://github.com/messa/tips/blob/master/OpenSSL.md

A través de este proyecto describiremos como crear una CA (Certificate Authority) usando OpenSSL, y como usarla para firmar certificados de cliente, de servidor, ...

La referencia es realmente buena y puede ser tomada prácticamente al pié de la letra para dicho propósito. La vamos a incluir en este documento, para luego dar paso a una versión adaptada a nuestras necesidades, con ligeras modificaciones.

# [Version] original

**Referencia:** https://github.com/messa/tips/blob/master/OpenSSL.md

## OpenSSL cheatsheet

### Generate CSR (Certificate Signing Request)

    openssl req -new -sha256 -newkey rsa:2048 -nodes \
        -keyout $domain.key -out $domain.csr

To verify generated CSR file:

    openssl req -noout -text -in $domain.csr


### Show all remote certificates

    openssl s_client -connect www.seznam.cz:443

- https://www.sslshopper.com/ssl-checker.html


### Make your own CA

For example for MongoDB deployment with SSL, or IPSec.
Should not be used to create a certificate for a public website.

Resources:

- Inspired by [jamielinux.com](https://jamielinux.com/docs/openssl-certificate-authority/index.html)

Directory structure that will be created:

    ├── intermediate-ca
    │   ├── certs
    │   │   ├── ca-chain.cert.pem
    │   │   ├── ca.cert.pem
    │   │   └── www.example.com.cert.pem
    │   ├── crl
    │   ├── crlnumber
    │   ├── csr
    │   │   ├── ca.csr.pem
    │   │   └── www.example.com.csr.pem
    │   ├── index.txt
    │   ├── index.txt.attr
    │   ├── newcerts
    │   │   └── 1000.pem
    │   ├── openssl.conf
    │   ├── private
    │   │   ├── ca.key.pem
    │   │   └── www.example.com.key.pem
    │   ├── serial
    └── root-ca
        ├── certs
        │   └── ca.cert.pem
        ├── crl
        ├── index.txt
        ├── index.txt.attr
        ├── newcerts
        │   └── 1000.pem
        ├── openssl.conf
        ├── private
        │   └── ca.key.pem
        ├── serial

#### 1. Prepare root and intermediate CA

__Prepare directory:__

    mkdir root-ca
    mkdir root-ca/{certs,crl,newcerts,private}
    chmod 700 root-ca/private
    touch root-ca/index.txt
    echo 1000 > root-ca/serial

__Create configuration file__ `root-ca/openssl.conf` from [__sample openssl.conf__](https://gist.github.com/messa/82cf72cdd51e894c890c).
See [jamielinux.com](https://jamielinux.com/docs/openssl-certificate-authority/create-the-root-pair.html)
for configuration options description.

- __Update `dir`__ in the `[ca_default]` section to correct value.

- Maybe you would like to update `default_days` in `[ca_default]`.

- I also recommend to set `countryName_default` and other defaults to your
  preferred values.

__Create the root key__:

    openssl genrsa -aes256 -out root-ca/private/ca.key.pem 4096
    # it will ask for password

    chmod 400 root-ca/private/ca.key.pem

__Create the root certificate:__

    openssl req \
      -config root-ca/openssl.conf \
      -key root-ca/private/ca.key.pem \
      -new -x509 -days 36500 -sha256 -extensions v3_ca \
      -out root-ca/certs/ca.cert.pem
    # it will ask for the root key password and for root certificate details;
    # enter something like 'Alice Ltd Root CA' as Common Name

    chmod 444 root-ca/certs/ca.cert.pem

Verify the root certificate:

    openssl x509 -noout -text -in root-ca/certs/ca.cert.pem

__Create the intermediate pair:__

    mkdir intermediate-ca
    mkdir intermediate-ca/{certs,crl,csr,newcerts,private}
    chmod 700 intermediate-ca/private
    touch intermediate-ca/index.txt
    echo 1000 > intermediate-ca/serial
    echo 1000 > intermediate-ca/crlnumber
    cp root-ca/openssl.conf intermediate-ca/openssl.conf

Change these options in the `intermediate-ca/openssl.conf`:

    [ CA_default ]
    dir             = /XXX/intermediate-ca
    policy          = policy_loose

Create the intermediate key:

    openssl genrsa -aes256 \
      -out intermediate-ca/private/ca.key.pem 4096
    # it will ask for intermediate key password

    chmod 400 intermediate-ca/private/ca.key.pem

Create the intermediate certificate:

    openssl req \
      -config intermediate-ca/openssl.conf \
      -new -sha256 \
      -key intermediate-ca/private/ca.key.pem \
      -out intermediate-ca/csr/ca.csr.pem
    # it will ask for intermediate key password and intermediate
    # certificate details; it must match the root cert details except
    # the Common Name, which I recommend to be something like
    # 'Alice Ltd Intermediate CA'

    openssl ca \
      -config root-ca/openssl.conf \
      -extensions v3_intermediate_ca \
      -days 36500 -notext -md sha256 \
      -in intermediate-ca/csr/ca.csr.pem \
      -out intermediate-ca/certs/ca.cert.pem
    # it will ask for root key password;
    # answer yes (y) to 'Sign the certificate' and 'commit'

    chmod 444 intermediate-ca/certs/ca.cert.pem

Verify the intermediate certificate:

    openssl x509 -noout -text \
      -in intermediate-ca/certs/ca.cert.pem

    openssl verify -CAfile root-ca/certs/ca.cert.pem \
      intermediate-ca/certs/ca.cert.pem

Create the certificate chain file:

    cat \
      intermediate-ca/certs/ca.cert.pem \
      root-ca/certs/ca.cert.pem > intermediate-ca/certs/ca-chain.cert.pem

    chmod 444 intermediate-ca/certs/ca-chain.cert.pem

#### 2. Create and sign server certificates

    name=www.example.com

Create key:

    openssl genrsa -aes256 \
      -out intermediate-ca/private/$name.key.pem 4096
    # you will be asked for key password

    chmod 400 intermediate-ca/private/$name.key.pem

Create CSR:

    openssl req -config intermediate-ca/openssl.conf \
      -key intermediate-ca/private/$name.key.pem \
      -new -sha256 -out intermediate-ca/csr/$name.csr.pem
    # it will ask for key password;
    # do not forget to enter Common Name (CN), usually it's hostname

Create certificate:

    # use usr_cert instead of server_cert if the certificate
    # is going to be used on client

    openssl ca -config intermediate-ca/openssl.conf \
      -extensions server_cert -days 36500 -notext -md sha256 \
      -in intermediate-ca/csr/$name.csr.pem \
      -out intermediate-ca/certs/$name.cert.pem

    chmod 444 intermediate-ca/certs/$name.cert.pem

Verify the certificate:

    openssl x509 -noout -text \
      -in intermediate-ca/certs/$name.cert.pem

    openssl verify -CAfile intermediate-ca/certs/ca-chain.cert.pem \
      intermediate-ca/certs/$name.cert.pem

When deploying to a server application,
you need to make the following files available:

- `ca-chain.cert.pem`
- `$name.key.pem`
- `$name.cert.pem`

# [Version] Release 1

Con ligeras modificaciones respecto a la versión original, adaptada a nuestras necesidades, tal como:
- Tenemos 2 archivos de configuracion, uno para la CA Root y otro para la CA Intermedia
- No usamos contraseña en las claves privadas, para que sea más fluido

## 1. Prepare root and intermediate CA

### Preparamos las carpetas

Tanto para la CA Root como para la CA Intermedia, vamos a preparar las carpetas necesarias, y a copiar los archivos de configuración correspondientes.

__Prepare directories CA Root__:

    mkdir root-ca
    mkdir root-ca/{certs,crl,newcerts,private}
    chmod 700 root-ca/private
    touch root-ca/index.txt
    echo 1000 > root-ca/serial
    cp openssl-ca-root.conf root-ca/openssl.conf

__Prepare directories CA Intermediate__:

    mkdir intermediate-ca
    mkdir intermediate-ca/{certs,crl,csr,newcerts,private}
    chmod 700 intermediate-ca/private
    touch intermediate-ca/index.txt
    echo 1000 > intermediate-ca/serial
    echo 1000 > intermediate-ca/crlnumber
    cp openssl-ca-intermediate.conf intermediate-ca/openssl.conf

### Root Certificate Authority (CA)

__Create the root key__

    openssl genrsa -out root-ca/private/ca.key.pem 4096
    chmod 400 root-ca/private/ca.key.pem

__Create the root certificate:__

Especificamos el Common Name (CN) como `GH Development Root CA`, y el resto de campos con nuestros datos.

    openssl req \
        -config ./root-ca/openssl.conf \
        -key ./root-ca/private/ca.key.pem \
        -new -x509 -days 36500 -sha256 -extensions v3_ca \
        -out ./root-ca/certs/ca.cert.pem
    > Country Name (2 letter code) [ES]:
    > State or Province Name [Madrid]:
    > Locality Name [Alcorcon]:
    > Organization Name [GH Development Ltd]:
    > Organizational Unit Name [IT]:
    > Domain Component []:
    > Common Name []:GH Development Root CA
    > Email Address [antoniomgh@gmail.com]:
    chmod 444 root-ca/certs/ca.cert.pem

__Verify the root certificate:__

    openssl x509 -noout -text -in ./root-ca/certs/ca.cert.pem

### Intermediate Certificate Authority (CA)

___Create the intermediate pair:___

__Create the intermediate key:__

    openssl genrsa -out ./intermediate-ca/private/ca.key.pem 4096
    chmod 400 intermediate-ca/private/ca.key.pem

__Create the intermediate certificate:__ 

Especificamos el Common Name (CN) como `GH Development Intermediate CA`, y el resto de campos con nuestros datos.

    openssl req \
          -config intermediate-ca/openssl.conf \
          -new -sha256 \
          -key intermediate-ca/private/ca.key.pem \
          -out intermediate-ca/csr/ca.csr.pem
    Country Name (2 letter code) [ES]:
    State or Province Name [Madrid]:
    Locality Name [Alcorcon]:
    Organization Name [GH Development Ltd]:
    Organizational Unit Name [IT]:
    Domain Component []:
    Common Name []:GH Development Intermediate CA
    Email Address [antoniomgh@gmail.com] 

__Firmamos el intermediate certificate con la CA Root:__ 

> **answer yes (y) to 'Sign the certificate' and 'commit'**

    openssl ca \
      -config root-ca/openssl.conf \
      -extensions v3_intermediate_ca \
      -days 36500 -notext -md sha256 \
      -in intermediate-ca/csr/ca.csr.pem \
      -out intermediate-ca/certs/ca.cert.pem
    # answer yes (y) to 'Sign the certificate' and 'commit'

    chmod 444 intermediate-ca/certs/ca.cert.pem

__Verify the intermediate certificate:__

    openssl x509 -noout -text \
      -in intermediate-ca/certs/ca.cert.pem

    openssl verify -CAfile root-ca/certs/ca.cert.pem \
      intermediate-ca/certs/ca.cert.pem

__Create the certificate chain file:__

    cat \
      intermediate-ca/certs/ca.cert.pem \
      root-ca/certs/ca.cert.pem > intermediate-ca/certs/ca-chain.cert.pem

    chmod 444 intermediate-ca/certs/ca-chain.cert.pem

## 2. Create and sign server certificates

Utilizaremos el nombre `www.example.com` para el certificado de servidor, aunque puede ser cualquier otro nombre. Es exclusivamente con fines de ilustrar la sección.

    export name=www.example.com

__Create key:__

    openssl genrsa \
      -out intermediate-ca/private/$name.key.pem 4096

    chmod 400 intermediate-ca/private/$name.key.pem

__Create CSR:__

> **Do not forget to enter Common Name (CN), usually it's hostname**

    openssl req -config intermediate-ca/openssl.conf \
          -key intermediate-ca/private/$name.key.pem \
          -new -sha256 -out intermediate-ca/csr/$name.csr.pem
      > Country Name (2 letter code) [ES]:
      > State or Province Name [Madrid]:
      > Locality Name [Alcorcon]:
      > Organization Name [GH Development Ltd]:
      > Organizational Unit Name [IT]:
      > Domain Component []:
      > Common Name []:www.example.com
      > Email Address [antoniomgh@gmail.com]:

__Create certificate:__

Creamos el certificado a partir del CSR y lo firmamos con la CA Intermedia.

> **answer yes (y) to 'Sign the certificate' and 'commit'**

    # use usr_cert instead of server_cert if the certificate
    # is going to be used on client
    openssl ca -config intermediate-ca/openssl.conf \
      -extensions server_cert -days 36500 -notext -md sha256 \
      -in intermediate-ca/csr/$name.csr.pem \
      -out intermediate-ca/certs/$name.cert.pem

    chmod 444 intermediate-ca/certs/$name.cert.pem

__Verify the certificate:__

    openssl x509 -noout -text \
      -in intermediate-ca/certs/$name.cert.pem

    openssl verify -CAfile intermediate-ca/certs/ca-chain.cert.pem \
      intermediate-ca/certs/$name.cert.pem

When deploying to a server application,
you need to make the following files available:

- `ca-chain.cert.pem`
- `$name.key.pem`
- `$name.cert.pem`

## 3. Otro tipo de certificados

El certificado de servidor es el más común, pero también podemos crear certificados de cliente, que se usan para autenticar a los clientes en el servidor, en lugar de usar un usuario y contraseña.

Para ello, al crear el certificado deberemos de utilizar la extensión `usr_cert` en lugar de `server_cert`, y el resto del proceso es exactamente igual.

> **answer yes (y) to 'Sign the certificate' and 'commit'**

    # use usr_cert instead of server_cert if the certificate
    # is going to be used on client
    openssl ca -config intermediate-ca/openssl.conf \
      -extensions usr_cert -days 36500 -notext -md sha256 \
      -in intermediate-ca/csr/$name.csr.pem \
      -out intermediate-ca/certs/$name.cert.pem

Al utilizar esta extension `usr_cert` utilizaremos dicha sección de la configuración openssl presente en el archivo `intermediate-ca/openssl.conf`, que tiene la siguiente configuración:

    [usr_cert]
    # Extensions for client certificates (man x509v3_config).
    basicConstraints        = CA:FALSE
    nsCertType              = client, email
    nsComment               = "OpenSSL Generated Client Certificate"
    subjectKeyIdentifier    = hash
    authorityKeyIdentifier  = keyid,issuer
    keyUsage                = critical, nonRepudiation, digitalSignature, keyEncipherment, dataEncipherment
    extendedKeyUsage        = clientAuth, emailProtection

# [Version] Release SAN

Hasta aquí todo perfecto, pero nos surge un pequeño problema, las extensiones Subject Alternative Name (SAN) no se están incluyendo en el certificado, y los navegadores modernos exigen que estén presentes, por lo que el certificado no es válido para los navegadores.

## ¿Qué son las extensiones SAN y por qué son obligatorias?

Las extensiones **SAN** (**Subject Alternative Name** o *Nombre Alternativo del Sujeto*) son un campo adicional de los certificados digitales X.509v3 que permite asociar **múltiples nombres de dominio, subdominios o direcciones IP** a un mismo y único certificado de seguridad.

Para entender su importancia hoy en día, hay que ver el problema que resolvieron:

### La evolución: Del Common Name (CN) al SAN

* **El pasado (Common Name):** Antiguamente, cuando creabas un certificado, ponías el dominio en el campo `Common Name` (ej. `commonName = ghsamlstack.localhost`). El problema es que el CN **solo permite un único nombre**. Si querías proteger el dominio raíz y un subdominio, necesitabas dos certificados distintos.
* **El presente (SAN):** La extensión SAN se creó para romper esa limitación. Permite añadir una lista de todos los dominios que quieras proteger bajo el mismo paraguas.

### ¿Por qué son estrictamente obligatorias hoy en día?

Si estás montando un entorno de desarrollo con subdominios (como tu stack proxy con SAML) y generas un certificado usando *solo* el Common Name, **los navegadores modernos (Chrome, Edge, Firefox, Safari) te darán un error crítico de seguridad**.

Desde hace unos años, los navegadores y los sistemas operativos **ignoran por completo el campo Common Name** para validar la identidad de un sitio web. La RFC 2818 estipuló que la validación del dominio debe hacerse *únicamente* a través de la extensión SAN. Si un certificado no tiene el bloque SAN configurado, el navegador asumirá que no es seguro.

## Nuestra solución

Las extensiones SAN se pueden configurar en 2 puntos diferentes de nuestro proceso, las cuales van a ser explicadas aquí.

El método preferido es **SAN en el certificado**

### SAN en el CSR

Utilizando el parámetro `reqexts` a la hora de generar el CSR, y añadiendo la configuración de las extensiones SAN en la sección `v3_req` del archivo de configuración de openssl.

Para utilizar esta opción, debemos haber generado previamente la clave y un fichero de configuración con la sección `v3_req`, que incluya la configuración de las extensiones SAN, tal como se muestra a continuación:

    [v3_req]
    subjectAltName=@alt_names
    
    [alt_names]
    DNS.0=*.ghsamlstack.localhost
    DNS.1=ghsamlstack.localhost
    DNS.2=home.ghsamlstack.localhost
    URI.1=https://example.com
    URI.2=spiffe://domain.local/ns/default/sa/frontend-service

Su nombre debe de seguir la nomenclatura `csr-<name>.conf`, donde <name> se corresponde con el nombre del certificado que estamos creando, y debe de estar ubicado en la carpeta `conf-clients`. 

    export name=mysite.org

__Create key:__

    openssl genrsa -out intermediate-ca/private/$name.key.pem 4096
    chmod 400 intermediate-ca/private/$name.key.pem

__Creamos el CSR:__

Para crear el CSR vamos a invocar un script que hemos creado con este fin, del modo (es importante especificar el Common Name cuando lo pida, en este caso `cn-samplesite.com`):

    ./gh-create-csr-san.sh $name 
    Country Name (2 letter code) [ES]:
    State or Province Name [Madrid]:
    Locality Name [Alcorcon]:
    Organization Name [GH Development Ltd]:
    Organizational Unit Name [IT]:
    Domain Component []:
    Common Name []:cn-samplesite.com
    Email Address [antoniomgh@gmail.com]:

Mostramos la información del CSR, para verificar que las extensiones SAN están presentes:

    openssl req -in intermediate-ca/csr/$name.csr.pem -text -noout

__Create certificate:__

Creamos el certificado a partir del CSR y lo firmamos con la CA Intermedia.

Cuidado, para que este paso tenga efecto y no pierda las extensiones SAN debe de estar activa la opción `copy_extensions = copy` en el bloque `[CA_default]` del archivo de configuración de la CA intermedia, ya que si no las perdería, por un motivo de seguridad no se realiza por defecto.

> **answer yes (y) to 'Sign the certificate' and 'commit'**

    # use usr_cert instead of server_cert if the certificate
    # is going to be used on client
    openssl ca -config intermediate-ca/openssl.conf \
      -extensions server_cert -days 36500 -notext -md sha256 \
      -in intermediate-ca/csr/$name.csr.pem \
      -out intermediate-ca/certs/$name.cert.pem

    chmod 444 intermediate-ca/certs/$name.cert.pem

__Verify the certificate:__

    openssl x509 -noout -text \
      -in intermediate-ca/certs/$name.cert.pem

    openssl verify -CAfile intermediate-ca/certs/ca-chain.cert.pem \
      intermediate-ca/certs/$name.cert.pem

Comprobaremos que nuestro certificado tiene las extensiones SAN correctamente configuradas, y que el navegador lo acepta sin problemas:

    Certificate:
      Data:
        Version: 3 (0x2)
        Serial Number: 4096 (0x1000)
        Signature Algorithm: sha256WithRSAEncryption
        Issuer: C=ES, ST=Madrid, O=GH Development Ltd, OU=IT, CN=GH Development Intermediate CA, emailAddress=antoniomgh@gmail.com
        Subject: C=ES, ST=Madrid, L=Alcorcon, O=GH Development Ltd, OU=IT, CN=Dummy Commonname, emailAddress=antoniomgh@gmail.com
        X509v3 extensions:
          X509v3 Subject Alternative Name: 
            DNS:*.ghsamlstack.localhost, DNS:ghsamlstack.localhost, DNS:home.ghsamlstack.localhost, URI:https://example.com, URI:spiffe://domain.local/ns/default/sa/frontend-service

When deploying to a server application,
you need to make the following files available:

- `ca-chain.cert.pem`
- `$name.key.pem`
- `$name.cert.pem`
- 
### SAN en el certificado

Este método es el más conveniente, no es necesario activar la opción `copy_extensions = copy` en el bloque `[CA_default]` del archivo de configuración de la CA intermedia, ya que las extensiones SAN se configuran directamente en el certificado, utilizando un archivo de extensiones, que se le pasa a OpenSSL a la hora de crear el certificado.

En este método vamos a crear el CSR del cliente de un modo normal, y es en el paso de crear el certificado y firmarlo a partir de dicho CSR cuando le incluimos el SAN.

Básicamente, lo que hemos hecho es crear un script para realizar el paso de generación del certificado, en el que será requerida una configuración, la cual será mergeada con la configuración de la CA intermedia, para que el certificado se cree con las extensiones SAN correctamente configuradas.

Para utilizar esta opción, debemos haber generado previamente la clave y un fichero de configuración con la sección `server_cert`, la cual sustituirá a la misma presente en la configuración de la CA intermedia, y que incluya la configuración de las extensiones SAN (aunque puede incluir otras secciones, tales como `req_distinguished_name` ), tal como se muestra a continuación:

    [req_distinguished_name]
    C=ES
    ST=Extremadura
    L=Alcorcon
    O=GH Tech
    OU=Labs
    CN=*.ghsamlstack.localhost
    
    [server_cert]
    basicConstraints        = CA:FALSE
    nsCertType              = server
    nsComment               = "OpenSSL Generated Server Certificate"
    subjectKeyIdentifier    = hash
    authorityKeyIdentifier  = keyid,issuer:always
    keyUsage                = critical, digitalSignature, keyEncipherment
    extendedKeyUsage        = serverAuth
    subjectAltName          = @alt_names
    
    [alt_names]
    DNS.0=*.ghsamlstack.localhost
    DNS.1=ghsamlstack.localhost
    DNS.2=home.ghsamlstack.localhost
    URI.1=https://example.com
    URI.2=spiffe://domain.local/ns/default/sa/frontend-service

Su nombre debe de seguir la nomenclatura `cert-<name>.conf`, donde <name> se corresponde con el nombre del certificado que estamos creando, y debe de estar ubicado en la carpeta `conf-clients`. 

    export name=samplesite.com

__Create key:__

    openssl genrsa -out intermediate-ca/private/$name.key.pem 4096
    chmod 400 intermediate-ca/private/$name.key.pem

__Create CSR:__

Este CSR no contendrá las extensiones SAN, ya que las vamos a configurar directamente en el certificado.

> **Do not forget to enter Common Name (CN), usually it's hostname**

    openssl req -config intermediate-ca/openssl.conf \
          -key intermediate-ca/private/$name.key.pem \
          -new -sha256 -out intermediate-ca/csr/$name.csr.pem
      > Country Name (2 letter code) [ES]:
      > State or Province Name [Madrid]:
      > Locality Name [Alcorcon]:
      > Organization Name [GH Development Ltd]:
      > Organizational Unit Name [IT]:
      > Domain Component []:
      > Common Name []:samplesite.com
      > Email Address [antoniomgh@gmail.com]:

__Create certificate:__

Para crear el certificado vamos a invocar un script que hemos creado con este fin. Este certificado puede incluir todos los atributos que queramos, pero lo importante es que incluya la sección `server_cert` con las extensiones SAN correctamente configuradas.

> **answer yes (y) to 'Sign the certificate' and 'commit'**

    ./gh-create-cert-san.sh $name
    chmod 444 intermediate-ca/certs/$name.cert.pem

__Verify the certificate:__

    openssl x509 -noout -text \
      -in intermediate-ca/certs/$name.cert.pem

    openssl verify -CAfile intermediate-ca/certs/ca-chain.cert.pem \
      intermediate-ca/certs/$name.cert.pem

Comprobaremos que nuestro certificado tiene las extensiones SAN correctamente configuradas, y que el navegador lo acepta sin problemas:

    Certificate:
      Data:
        Version: 3 (0x2)
        Issuer: C=ES, ST=Madrid, O=GH Development Ltd, OU=IT, CN=GH Development Intermediate CA, emailAddress=antoniomgh@gmail.com
        Subject: C=ES, ST=Madrid, L=Alcorcon, O=GH Development Ltd, OU=IT, CN=samplesite.com, emailAddress=antoniomgh@gmail.com
        X509v3 extensions:
          X509v3 Subject Alternative Name: 
            DNS:*.ghsamlstack.localhost, DNS:ghsamlstack.localhost, DNS:home.ghsamlstack.localhost, DNS:ldap.ghsamlstack.localhost, DNS:sp.simplesamlphp.ghsamlstack.localhost, DNS:idp.simplesamlphp.ghsamlstack.localhost, DNS:sp.shibboleth.ghsamlstack.localhost, DNS:idp.shibboleth.ghsamlstack.localhost, DNS:cas.ghsamlstack.localhost, URI:https://example.com, URI:spiffe://domain.local/ns/default/sa/frontend-service

When deploying to a server application,
you need to make the following files available:

- `ca-chain.cert.pem`
- `$name.key.pem`
- `$name.cert.pem`