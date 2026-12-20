# =============================================================================
#  Image für das Rust Ferrite Egg
#  Läuft für die neue Engine (Ferrite, .NET 11) und die alte Unity-Version.
# =============================================================================
FROM mcr.microsoft.com/dotnet/runtime:11.0 AS dotnet

FROM debian:13-slim

LABEL org.opencontainers.image.source="https://github.com/Danevi01/rust-ferrite" \
      org.opencontainers.image.description="Rust Dedicated Server (Ferrite + Unity) für Pterodactyl" \
      org.opencontainers.image.licenses="MIT"

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
        ca-certificates curl wget unzip tar iproute2 procps tini tzdata \
        nodejs node-ws \
        lib32gcc-s1 lib32stdc++6 lib32z1 \
        libatomic1 libgcc-s1 libstdc++6 zlib1g libunwind8 \
        libicu76 libssl3t64 libgssapi-krb5-2 \
        libsdl2-2.0-0 \
 && rm -rf /var/lib/apt/lists/* \
 && useradd --create-home --home-dir /home/container --shell /bin/bash container

# .NET 11 Laufzeit – Ferrite bringt eine eigene mit, Carbon-Launcher/Tools können sie nutzen
COPY --from=dotnet /usr/share/dotnet /usr/share/dotnet
RUN ln -s /usr/share/dotnet/dotnet /usr/local/bin/dotnet

COPY entrypoint.sh /entrypoint.sh
COPY rust/ /opt/rust/
RUN chmod 755 /entrypoint.sh /opt/rust/start.sh

USER container
ENV USER=container HOME=/home/container DOTNET_CLI_TELEMETRY_OPTOUT=1
WORKDIR /home/container

STOPSIGNAL SIGINT
ENTRYPOINT ["/usr/bin/tini", "-g", "--"]
CMD ["/bin/bash", "/entrypoint.sh"]
