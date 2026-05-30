-- Flex configuration that wraps osm2pgsql's bundled compatible.lua
--
-- This file loads the standard compatible.lua from osm2pgsql's installation.
-- Custom tags (wikidata, wikipedia, etc.) are stored in the hstore column.
--
-- Tables created: planet_osm_point, planet_osm_line, planet_osm_polygon, planet_osm_roads

-- Configuration variables (compatible.lua reads these as globals)
-- See: https://github.com/osm2pgsql-dev/osm2pgsql/blob/master/flex-config/compatible.lua

-- Enable hstore column for additional tags (equivalent to -k flag)
hstore = true
hstore_all = false
hstore_match_only = false

-- Table name prefix
prefix = 'planet_osm'

-- Output projection (3857 = Web Mercator, 4326 = WGS84)
srid = 3857

-- Keep coastlines (equivalent to -K flag)
keep_coastlines = false

-- Write multipolygons as multipolygons (equivalent to -G flag)
multi_geometry = false

-- Path to compatible.lua (bundled in this image)
local compatible_path = '/usr/local/bin/compatible.lua'

-- Load compatible.lua
local f = io.open(compatible_path, 'r')
if f then
    f:close()
    dofile(compatible_path)
    print('osm2pgsql flex: Loaded ' .. compatible_path)
else
    error('Could not find compatible.lua at: ' .. compatible_path ..
          '\nEnsure osm2pgsql flex-config files are installed.')
end
