FROM docker.io/redhat/ubi10-minimal:10.1 AS builder
ARG DUPLICATI_VERSION
ENV DUPLICATI_DIR=/opt/duplicati
ENV PATH="/usr/local/bin:/usr/share/dotnet:${PATH}"

RUN set -eux; \
    microdnf install -y \
        ca-certificates wget unzip tar gnupg dirmngr gawk gzip && \
    microdnf clean all
#TODO: ajouter
# RUN microdnf clean all && rm -rf /var/cache/*

# Install dotnet
RUN set -eux; \
    wget -q -O /tmp/dotnet-install.sh https://dot.net/v1/dotnet-install.sh; \
    chmod +x /tmp/dotnet-install.sh; \
    /tmp/dotnet-install.sh --version latest --install-dir /usr/share/dotnet --runtime aspnetcore;
#TODO: indiquer une version précise de dotnet plutôt que "latest" pour plus de stabilité
#TODO: vérifier la signature du script d'installation de dotnet
	
# Download duplicati
ARG DUPLICATI_ASSET_URL="https://github.com/duplicati/duplicati/releases/download/v${DUPLICATI_VERSION}/duplicati-${DUPLICATI_VERSION}-linux-x64-cli.zip"
#TODO: vérifier la signature GPG des releases de duplicati (si disponible)
RUN set -eux; \
    wget -qO /tmp/duplicati.zip "${DUPLICATI_ASSET_URL}" || (echo "Failed to download ${DUPLICATI_ASSET_URL}" && exit 1); \
    unzip -q /tmp/duplicati.zip -d /tmp/duplicati_extract; \
    if [ -d /tmp/duplicati_extract/Duplicati ]; then \
        mv /tmp/duplicati_extract/Duplicati ${DUPLICATI_DIR}; \
    else \
        mv /tmp/duplicati_extract/* ${DUPLICATI_DIR}; \
    fi; \
    rm -rf /tmp/duplicati.zip /tmp/duplicati_extract; \
    chown -R root:root ${DUPLICATI_DIR}
	
########### Final runtime image (minimal)
FROM docker.io/redhat/ubi10-minimal:10.1
ENV DUPLICATI_DIR=/opt/duplicati \
    DUPLICATI__SERVER_DATAFOLDER=/duplicati/config
ENV PATH="/opt/duplicati:/usr/local/bin:/usr/share/dotnet:${PATH}"
#TODO: ajouter
# ENV LC_ALL=en_US.UTF-8
# ENV LANG=en_US.UTF-8
# pour éviter les warnings .NET sur les locales


# Runtime deps only
RUN set -eux; \
    microdnf install -y \
        ca-certificates unzip glibc-langpack-en libicu && \
    microdnf clean all
#TODO: ajouter tzdata pour les timestamps dans les logs si besoin
#TODO: ajouter
# RUN microdnf clean all && rm -rf /var/cache/*

# Copier les artefacts depuis le builder
COPY --from=builder /opt/duplicati ${DUPLICATI_DIR}
COPY --from=builder /usr/share/dotnet /usr/share/dotnet
#TODO: ajouter
# ENV DOTNET_EnableDiagnostics=0
# désactive les endpoints de debug .NET dans le conteneur

#TODO: ajouter
# ENV ASPNETCORE_URLS=http://0.0.0.0:8200
# si tu exposes l’UI (même si tu utilises le CLI, c’est propre)
RUN set -eux; \
    # Ensure /usr/local/bin exists and only create symlink if dotnet binary is present
    if [ -x /usr/share/dotnet/dotnet ]; then \
        mkdir -p /usr/local/bin; \
        ln -sf /usr/share/dotnet/dotnet /usr/local/bin/dotnet; \
    else \
        echo "WARNING: dotnet binary not found in /usr/share/dotnet, skipping symlink" >&2; \
    fi

# Create system group/user with specified UID/GID (allows mapping to host UID/GID)
RUN set -eux; \
    mkdir -p /duplicati/data /duplicati/config /home/duplicati;

# Copier entrypoint , et rendre exécutables
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh && \
    chown root:root /usr/local/bin/entrypoint.sh
    #chmod 644 /duplicati/config/env/*.toml

WORKDIR /home/duplicati

#TODO: ajouter
# VOLUME ["/duplicati/config", "/duplicati/data"]
# Cela aide Docker à comprendre que ces dossiers doivent être persistants

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD ["help"]
