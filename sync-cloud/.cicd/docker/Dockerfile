FROM docker.io/redhat/ubi10-minimal:10.1 AS builder
ARG RCLONE_VERSION
ENV RCLONE_DIR=/opt/rclone
ENV PATH="/usr/local/bin:${PATH}"

RUN set -eux; \
    microdnf install -y \
        ca-certificates wget unzip && \
    microdnf clean all
#TODO: ajouter
# RUN microdnf clean all && rm -rf /var/cache/*

# Download rclone
ARG RCLONE_ASSET_URL="https://github.com/rclone/rclone/releases/download/${RCLONE_VERSION}/rclone-${RCLONE_VERSION}-linux-amd64.zip"
#TODO: vérifier la signature GPG des releases de rclone (si disponible)
RUN set -eux; \
    wget -qO /tmp/rclone.zip "${RCLONE_ASSET_URL}" || (echo "Failed to download ${RCLONE_ASSET_URL}" && exit 1); \
    unzip -q /tmp/rclone.zip -d /tmp/rclone_extract; \
    mkdir -p ${RCLONE_DIR}; \
    find /tmp/rclone_extract -name "rclone" -type f -executable -exec mv {} ${RCLONE_DIR}/rclone \;; \
    rm -rf /tmp/rclone.zip /tmp/rclone_extract; \
    chown -R root:root ${RCLONE_DIR}; \
    chmod +x ${RCLONE_DIR}/rclone
	
########### Final runtime image (minimal)
FROM docker.io/redhat/ubi10-minimal:10.1
ENV RCLONE_DIR=/opt/rclone \
    RCLONE_CONFIG=/rclone/config/rclone.conf
ENV PATH="/opt/rclone:/usr/local/bin:${PATH}"
#TODO: ajouter
# ENV LC_ALL=en_US.UTF-8
# ENV LANG=en_US.UTF-8
# pour éviter les warnings sur les locales


# Runtime deps only
RUN set -eux; \
    microdnf install -y \
        ca-certificates bash && \
    microdnf clean all
#TODO: ajouter tzdata pour les timestamps dans les logs si besoin
#TODO: ajouter
# RUN microdnf clean all && rm -rf /var/cache/*

# Copier les artefacts depuis le builder
COPY --from=builder /opt/rclone ${RCLONE_DIR}

RUN set -eux; \
    # Create symlink for rclone in /usr/local/bin
    mkdir -p /usr/local/bin; \
    ln -sf ${RCLONE_DIR}/rclone /usr/local/bin/rclone

# Create system directories for rclone
RUN set -eux; \
    mkdir -p /rclone/data /rclone/config /home/rclone;

# Copier entrypoint et scripts, et rendre exécutables
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh && \
    chown -R root:root /usr/local/bin/entrypoint.sh

WORKDIR /home/rclone

#TODO: ajouter
# VOLUME ["/rclone/config", "/rclone/data"]
# Cela aide Docker à comprendre que ces dossiers doivent être persistants

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD ["help"]
