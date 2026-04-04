FROM debian:trixie-backports

ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update 
RUN apt-get install -y \
        osm2pgsql/trixie-backports \
        postgresql-client-17 \
        osmctools
# clean up
RUN apt-get clean \
        && rm -rf /var/lib/apt/lists/*

ADD ./osm-importer.sh /usr/local/bin/osm-importer.sh
ADD ./custom.style /usr/local/bin/custom.style
ADD ./flex-config.lua /usr/local/bin/flex-config.lua
ADD ./compatible.lua /usr/local/bin/compatible.lua
WORKDIR /osm