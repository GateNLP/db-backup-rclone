FROM --platform=$BUILDPLATFORM alpine:3.24 AS deps
ARG TARGETARCH

RUN --mount=type=cache,target=/etc/apk/cache apk add --update-cache dpkg
WORKDIR /tmp

# Download and unpack rclone
ARG VERSION_RCLONE=current
RUN mkdir -p /dependencies && \
    wget https://downloads.rclone.org/${VERSION_RCLONE#current}/rclone-${VERSION_RCLONE}-linux-${TARGETARCH/aarch/arm}.zip -O rclone.zip && \
    unzip -j rclone.zip 'rclone*/rclone' -d /dependencies

# Download and unpack rage
ARG VERSION_RAGE=0.13.0
RUN wget https://github.com/str4d/rage/releases/download/v${VERSION_RAGE}/rage-musl_${VERSION_RAGE}-1_${TARGETARCH}.deb -O rage.deb && \
    dpkg-deb --fsys-tarfile rage.deb | tar xf - -C /dependencies --strip-components=3 ./usr/bin/rage
    

FROM alpine:3.24 AS base

# Create unprivileged user and make a temporary dir for the backup files
RUN addgroup -g 1001 dbbackup && \
    adduser -u 1001 -G dbbackup -D dbbackup && \
    install -d -o 1001 -g 1001 -m 1777 /scratch

RUN --mount=type=cache,target=/etc/apk/cache apk add --update-cache envsubst

# Copy dependencies
COPY --from=deps /dependencies /usr/local/bin/

# Tell rclone not to attempt to read/write a config file by default - all
# configuration will be coming from environment variables
ENV RCLONE_CONFIG=/dev/null
# Assume RCLONE_CONFIG_STORE_* for configuration by default
ENV REMOTE_NAME=store
WORKDIR /scratch

COPY common.sh /common.sh

FROM base AS postgresql

ARG VERSION_DB=17

RUN --mount=type=cache,target=/etc/apk/cache apk add postgresql${VERSION_DB}-client

COPY postgresql/backup.sh /backup.sh

USER 1001:1001

ENTRYPOINT ["/backup.sh"]

FROM base AS mariadb

RUN --mount=type=cache,target=/etc/apk/cache apk add mariadb-client

COPY mariadb/backup.sh /backup.sh

USER 1001:1001

ENTRYPOINT ["/backup.sh"]
