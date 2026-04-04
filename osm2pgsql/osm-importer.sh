#!/bin/bash
# Updated author: Ariel Kadouri
# Original author: Rex Tsai <rex.cc.tsai@gmail.com> https://github.com/OsmHackTW/osm2pgsql-docker

export PGPASSWORD=$PG_ENV_POSTGRES_PASSWORD
echo DATADIR=${DATADIR:="/osm/data"}
echo PBF=${PBF:=$DATADIR/$(echo $REGION | grep -o '[^/]*$')-latest.osm.pbf}
HOST=download.geofabrik.de

# Output mode: pgsql (default) or flex
OSM2PGSQL_MODE=${OSM2PGSQL_MODE:-pgsql}
echo "OSM2PGSQL_MODE=$OSM2PGSQL_MODE"

# Build style arguments based on mode
if [[ "$OSM2PGSQL_MODE" == "flex" ]]; then
    LUA_CONFIG=${OSM2PGSQL_LUA_CONFIG:-/usr/local/bin/flex-config.lua}
    echo "Using Flex output with config: $LUA_CONFIG"
    STYLE_ARGS="--output flex --style $LUA_CONFIG"
    # Flex mode: -k is handled in Lua config, no --extra-attributes
    IMPORT_ARGS="-v --create --slim --cache 4000"
    UPDATE_ARGS="-v"
else
    echo "Using pgsql output with custom.style"
    STYLE_ARGS="--style /usr/local/bin/custom.style"
    IMPORT_ARGS="-v -k --create --slim --cache 4000 --extra-attributes"
    UPDATE_ARGS="-v -k --extra-attributes"
fi

if psql --no-password -h $PG_PORT_5432_TCP_ADDR -U $PG_ENV_POSTGRES_USER $PG_ENV_POSTGRES_DB -c "select * from osm2pgsql_properties;"; then
    echo "Updating."
    osm2pgsql-replication update \
        --host $PG_PORT_5432_TCP_ADDR \
        --database $PG_ENV_POSTGRES_DB \
        --username $PG_ENV_POSTGRES_USER \
        -- $UPDATE_ARGS $STYLE_ARGS
else
    echo "Database not ready, need to initialize."
    if [[ -f "$PBF" ]]; then
        echo "Using local file at $PBF"
    else
        echo "$PBF File not found, downloading..."
        wget -O "${PBF}" http://$HOST/${REGION}-latest.osm.pbf
    fi

    psql --no-password \
        -h $PG_PORT_5432_TCP_ADDR -p $PG_PORT_5432_TCP_PORT \
        -U $PG_ENV_POSTGRES_USER $PG_ENV_POSTGRES_DB \
        -c "CREATE EXTENSION IF NOT EXISTS hstore"

    osm2pgsql $IMPORT_ARGS \
        $STYLE_ARGS \
        --host $PG_PORT_5432_TCP_ADDR \
        --database $PG_ENV_POSTGRES_DB \
        --user $PG_ENV_POSTGRES_USER \
        --port $PG_PORT_5432_TCP_PORT \
        $PBF

    osm2pgsql-replication init \
        --host $PG_PORT_5432_TCP_ADDR \
        --database $PG_ENV_POSTGRES_DB \
        --user $PG_ENV_POSTGRES_USER \
        --port $PG_PORT_5432_TCP_PORT --osm-file $PBF
fi