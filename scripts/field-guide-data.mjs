import { readFile } from 'node:fs/promises';
import { pathToFileURL } from 'node:url';
import { project } from './build-godot-data.mjs';
import { currentFootprints } from './build-lidar-2023.mjs';

// The preview, Pages build and importer must agree on which buildings still exist.
export async function loadFieldGuideData() {
  const city = JSON.parse(await readFile(new URL('../godot/data/buildings.json', import.meta.url)));
  const lidar = JSON.parse(await readFile(new URL('../godot/data/lidar_2023.json', import.meta.url)));
  const opening = new Set(city.buildings.map(b => b.id));
  const additions = new Map(lidar.additions.map(b => [b.id, b]));
  const [west, south] = project(city.bbox);
  const [east, north] = project(city.bbox.slice(2));
  const buildings = [], wider_buildings = [];
  for (const { id, height_m, polygons } of currentFootprints(city, lidar)) {
    const footprint = { id, height_m, polygons: polygons.map(({ rings }) => ({ rings })) };
    const addition = additions.get(id);
    if (addition?.address) footprint.address = addition.address;
    // Keep the original survey zones. Classify new outlines by the opening window.
    const inOpening = addition
      ? polygons.some(p => p.rings[0].some(([x, z]) => x >= west && x <= east && z >= north && z <= south))
      : opening.has(id);
    (inOpening ? buildings : wider_buildings).push(footprint);
  }
  return {
    origin: city.origin, streets: city.streets, wider_streets: city.wider_streets,
    source: city.source, street_source: city.street_source, additions_source: lidar.source,
    retiredIds: lidar.superseded.map(b => b.id), buildings, wider_buildings
  };
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.stdout.write(JSON.stringify(await loadFieldGuideData()));
}
