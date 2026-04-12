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

# Dynamic memory/performance detection
# Override with env vars: OSM2PGSQL_CACHE, OSM2PGSQL_FLAT_NODES, OSM2PGSQL_PROCS
detect_memory_settings() {
    # Get available RAM in MB
    local AVAILABLE_RAM_MB=$(free -m | awk '/^Mem:/{print $7}')
    local TOTAL_RAM_MB=$(free -m | awk '/^Mem:/{print $2}')
    
    # Get PBF file size in MB (0 if file doesn't exist yet)
    local PBF_SIZE_MB=0
    if [[ -f "$PBF" ]]; then
        PBF_SIZE_MB=$(($(stat -c%s "$PBF") / 1024 / 1024))
    fi
    
    echo "Detected: Total RAM=${TOTAL_RAM_MB}MB, Available RAM=${AVAILABLE_RAM_MB}MB, PBF size=${PBF_SIZE_MB}MB"
    
    # Auto-detect number of processes (cap at 8, or CPU cores) if not set
    if [[ -z "$OSM2PGSQL_PROCS" ]]; then
        local CPU_CORES=$(nproc)
        OSM2PGSQL_PROCS=$(( CPU_CORES > 8 ? 8 : CPU_CORES ))
    fi
    
    # If flat nodes path explicitly set, use it
    if [[ -n "$OSM2PGSQL_FLAT_NODES" ]]; then
        OSM2PGSQL_CACHE=${OSM2PGSQL_CACHE:-0}
        echo "Auto-config: Using flat nodes at $OSM2PGSQL_FLAT_NODES, cache=${OSM2PGSQL_CACHE}MB"
        return
    fi
    
    # Decision: Use flat nodes for large imports (PBF > 2GB)
    if [[ $PBF_SIZE_MB -gt 2000 ]]; then
        # Large import: use flat nodes, no cache needed
        OSM2PGSQL_FLAT_NODES="$DATADIR/flat-nodes.bin"
        OSM2PGSQL_CACHE=${OSM2PGSQL_CACHE:-0}
        echo "Auto-config: Using flat nodes (PBF > 2GB), cache=${OSM2PGSQL_CACHE}MB"
    else
        # Small import: use cache, no flat nodes
        OSM2PGSQL_FLAT_NODES=""
        # Cache = min(PBF size, 75% of available RAM, leaving 4GB for PostgreSQL)
        if [[ -z "$OSM2PGSQL_CACHE" ]]; then
            local MAX_CACHE=$(( (AVAILABLE_RAM_MB - 4000) * 75 / 100 ))
            [[ $MAX_CACHE -lt 0 ]] && MAX_CACHE=800
            if [[ $PBF_SIZE_MB -gt 0 && $PBF_SIZE_MB -lt $MAX_CACHE ]]; then
                OSM2PGSQL_CACHE=$PBF_SIZE_MB
            else
                OSM2PGSQL_CACHE=$MAX_CACHE
            fi
        fi
        echo "Auto-config: No flat nodes (small import), cache=${OSM2PGSQL_CACHE}MB"
    fi
}

# Run detection
detect_memory_settings

echo "Final config: Cache=${OSM2PGSQL_CACHE}MB, Flat nodes=${OSM2PGSQL_FLAT_NODES:-disabled}, Processes=$OSM2PGSQL_PROCS"

# Build flat-nodes arg only if set
if [[ -n "$OSM2PGSQL_FLAT_NODES" ]]; then
    FLAT_NODES_ARG="--flat-nodes $OSM2PGSQL_FLAT_NODES"
else
    FLAT_NODES_ARG=""
fi

if [[ "$OSM2PGSQL_MODE" == "flex" ]]; then
    LUA_CONFIG=${OSM2PGSQL_LUA_CONFIG:-/usr/local/bin/flex-config.lua}
    echo "Using Flex output with config: $LUA_CONFIG"
    STYLE_ARGS="--output flex --style $LUA_CONFIG"
    # Flex mode: -k is handled in Lua config, no --extra-attributes
    IMPORT_ARGS="-v --create --slim --cache $OSM2PGSQL_CACHE $FLAT_NODES_ARG --number-processes $OSM2PGSQL_PROCS"
    UPDATE_ARGS="-v"
else
    echo "Using pgsql output with custom.style"
    STYLE_ARGS="--style /usr/local/bin/custom.style"
    IMPORT_ARGS="-v -k --create --slim --cache $OSM2PGSQL_CACHE $FLAT_NODES_ARG --number-processes $OSM2PGSQL_PROCS --extra-attributes"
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