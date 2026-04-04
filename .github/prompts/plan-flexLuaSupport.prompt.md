# Plan: Add Flex/Lua Support to osm2pgsql Docker

## Summary
Add support for osm2pgsql Flex output (Lua configuration) alongside the existing .style approach, selectable via environment variables. Default Flex config will mimic the current pgsql output schema (planet_osm_point/line/polygon/roads) while including the custom tags from the existing custom.style.

## Requirements
- Support both .style and Flex/Lua approaches (env var selectable)
- Default Flex behavior mimics current schema
- Allow providing a custom Lua file path
- Named columns + hstore for tags (same as current)
- Basic multipolygon relation support

---

## Steps

### Phase 1: Create Default Flex Configuration

1. Create `osm2pgsql/flex-config.lua` based on osm2pgsql's `compatible.lua`
   - Defines tables: `planet_osm_point`, `planet_osm_line`, `planet_osm_polygon`, `planet_osm_roads`
   - Include all tags from current `custom.style` as columns
   - Add custom tags: `wikidata`, `name:etymology:wikidata`, `wikipedia`, `name:etymology:wikipedia`, `osm_timestamp`
   - Support hstore via `-k` flag (configurable variable)
   - Implement `process_node`, `process_way`, `process_relation` functions
   - Handle area vs linear detection, z_order calculation, deleted tags filtering

### Phase 2: Update Shell Script

2. Modify `osm2pgsql/osm-importer.sh` to support mode selection
   - Add environment variable `OSM2PGSQL_MODE` (values: `pgsql`|`flex`, default: `pgsql`)
   - Add environment variable `OSM2PGSQL_LUA_CONFIG` for custom Lua file path (optional)
   - Default Lua path: `/usr/local/bin/flex-config.lua`
   - Build osm2pgsql command dynamically based on mode:
     - `pgsql` mode: `--style /usr/local/bin/custom.style`
     - `flex` mode: `--output flex --style <lua_path>`
   - Apply same logic for both initial import and replication update commands

### Phase 3: Update Dockerfile

3. Modify `osm2pgsql/Dockerfile`
   - Add `COPY` for `flex-config.lua` to `/usr/local/bin/flex-config.lua`
   - Fix typo: change `/user/local/bin/` to `/usr/local/bin/` for consistency

### Phase 4: Update Docker Compose

4. Update `docker-compose.yml` with new environment variables
   - Add `OSM2PGSQL_MODE: flex` (or `pgsql` for backward compatibility)
   - Add optional `OSM2PGSQL_LUA_CONFIG` for custom Lua file
   - Add volume mount example (commented) for custom Lua files

---

## Relevant Files

- [osm2pgsql/custom.style](osm2pgsql/custom.style) — Reference for all tags to include in Lua config; lists 80+ tags with linear/polygon/delete flags
- [osm2pgsql/osm-importer.sh](osm2pgsql/osm-importer.sh) — Modify to add mode branching; reference `osm2pgsql` and `osm2pgsql-replication` command patterns at lines 14-17 and 30-40
- [osm2pgsql/Dockerfile](osm2pgsql/Dockerfile) — Add COPY for Lua file; fix path typo (`/user/` → `/usr/`)
- [docker-compose.yml](docker-compose.yml) — Add new env vars in `osm2pgsql.environment` section (lines 14-18)
- **Reference**: [osm2pgsql compatible.lua](https://github.com/osm2pgsql-dev/osm2pgsql/blob/master/flex-config/compatible.lua) — Use as template for pgsql-compatible Flex output

---

## Verification

1. **Syntax check**: Run `luac -p flex-config.lua` to validate Lua syntax
2. **Style mode test**: `docker compose up` with `OSM2PGSQL_MODE=style` — verify existing behavior unchanged
3. **Flex mode test**: `docker compose up` with `OSM2PGSQL_MODE=flex` — verify tables created: `planet_osm_point`, `planet_osm_line`, `planet_osm_polygon`, `planet_osm_roads`
4. **Schema comparison**: Query `\d planet_osm_point` in both modes — columns should match (access, amenity, name, wikidata, etc.)
5. **Custom Lua test**: Set `OSM2PGSQL_LUA_CONFIG=/osm/data/my-config.lua` — verify custom config is used
6. **Replication test**: After initial import, run container again — verify update mode works in both style/flex modes

---

## Decisions

- **Environment variable naming**: Using `OSM2PGSQL_MODE` and `OSM2PGSQL_LUA_CONFIG` to be explicit
- **Default mode**: Keeping `pgsql` as default for backward compatibility (existing users unaffected)
- **Lua file location**: `/usr/local/bin/flex-config.lua` matches existing pattern for custom.style
- **hstore handling**: Flex config will read `-k` flag presence from command line (passed through `-- -k` args)

---

## Further Considerations

1. **Extra attributes support**: The `--extra-attributes` flag includes metadata columns. In Flex mode, this requires explicit column definitions (`osm_user`, `osm_uid`, `osm_version`, `osm_changeset`, `osm_timestamp`). Should these be included by default in the Lua config, or made optional? **Recommendation**: Include them by default since custom.style already has `osm_timestamp`.

No, we can remove these columns.

2. **Column naming**: The `compatible.lua` uses underscores for column names (`addr_housename`) while pgsql output uses colons (`addr:housename`). Should we match the colon format exactly or use the underscore convention? **Recommendation**: Use colons to maintain exact compatibility with existing queries.

We can change these. Save compatible.lua to this repostiroy and leave a comment indiciating where it is from (including the commit).
