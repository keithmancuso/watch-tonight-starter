// Projects real country shapes (Natural Earth 50m via world-atlas) for a story map.
import { readFileSync } from "node:fs";
import { geoConicConformal, geoPath } from "d3-geo";
import { feature, mesh } from "topojson-client";
const topo = JSON.parse(readFileSync(new URL(".cache/countries-50m.json", import.meta.url)));
export function buildGeo({ W = 1920, H = 1080, rotateLon = -25, fit = [[12, 44], [40, 56]], countries = {}, borders = [] }) {
  const all = feature(topo, topo.objects.countries);
  const proj = geoConicConformal().parallels([45, 55]).rotate([rotateLon, 0])
    .fitExtent([[0, 0], [W, H]], { type: "MultiPoint", coordinates: fit.flatMap(([a, b]) => [[a, b]]).concat([[fit[0][0], fit[1][1]], [fit[1][0], fit[0][1]]]) });
  const path = geoPath(proj);
  const byName = {};
  const shapes = all.features.map(f => {
    const d = path(f); if (!d) return null;
    const b = path.bounds(f);
    if (b[1][0] < -W || b[0][0] > 2 * W || b[1][1] < -H || b[0][1] > 2 * H) return null;
    const name = f.properties.name; byName[name] = f;
    return { name, d: d.replace(/(\.\d)\d+/g, "$1") };
  }).filter(Boolean);
  const meshes = borders.map(([a, b]) => {
    const A = topo.objects.countries.geometries.find(g => g.properties.name === a);
    const B = topo.objects.countries.geometries.find(g => g.properties.name === b);
    return { key: a + "|" + b, d: path(mesh(topo, topo.objects.countries, (x, y) => (x === A && y === B) || (x === B && y === A))).replace(/(\.\d)\d+/g, "$1") };
  });
  const pt = (lon, lat) => proj([lon, lat]).map(v => +v.toFixed(1));
  const box = (lon0, lat0, lon1, lat1) => { const a = pt(lon0, lat1), b = pt(lon1, lat0); return [a[0], a[1], b[0], b[1]]; };
  return { shapes, meshes, pt, box };
}
