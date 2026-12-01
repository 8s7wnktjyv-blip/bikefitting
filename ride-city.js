import * as THREE from './vendor/three.module.js';
import { loadAssets, loadHDRI, waveTexture, glowTexture, shadeTexture } from './ride-assets.js?v=263';

/* FYF Ride – Low-Poly-Radspiel (v.262).
   Einheit: 1 Szene-Einheit = 1 Meter. Die Welt besteht aus Kacheln (TILE),
   die mit dem Tempo nach hinten wandern und wiederverwendet werden.
   Alles ist erzeugt – echte Texturen/HDRI kommen nur dazu, wenn sie da sind. */
const TILE = 220;
const TILE_COUNT = 10;
const PALETTE = {
  asphalt: '#3a4048', line: '#f2f0e6', curb: '#cfcabd',
  grass: '#5d9e52', forest: '#2f6b3f', field: '#9dbf55',
  sand: '#e6d3a8', water: '#2f6fbf',
  house: ['#efe0c8', '#e3c4b4', '#c9dcd8', '#f0d6a8', '#d8bcc8', '#cfe0bc', '#f2cdb8'],
  roof: ['#b4563f', '#7d4a3c', '#4f6473', '#c8794f', '#8a5a6a'],
  hill: ['#79a961', '#5f9a67', '#8db85f'],
  trunk: '#7a5b41', leaf: ['#2f7a3f', '#3d8a49', '#28633a'],
  sky: ['#3f7fc4', '#8ec0e4', '#dbeaf6'],
  jersey: '#e0523c', shorts: '#1f2b33', skin: '#cf9f80'
};
const MATERIAL_CACHE = new Map(), ROD_GEOMETRIES = new Map();
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));

/* v.267 Kurven: seitlicher Versatz je Kachel, stetig über die Kachelgrenzen
   (Smoothstep ⇒ waagrechte Steigung an jeder Grenze, kein Knick).
   Sprint-Kachel (Index 3) bleibt gerade, Kachel 9 endet flach (Umlauf). */
const CURVE_BOUNDS = [0, 3.2, -2.4, 0, 0, 2.8, -3.4, 2.2, -2.6, 0, 0];
let curveAmp = 1, buildIndex = 0;
function curveX(index, localZ) {
  const i = Math.max(0, Math.min(TILE_COUNT - 1, index));
  const t = clamp(localZ / TILE, 0, 1), s = t * t * (3 - 2 * t);
  return (CURVE_BOUNDS[i] + (CURVE_BOUNDS[i + 1] - CURVE_BOUNDS[i]) * s) * curveAmp;
}

function standard(color, extra = {}) {
  const key = `${color}:${JSON.stringify(extra)}`;
  if (!MATERIAL_CACHE.has(key)) MATERIAL_CACHE.set(key, new THREE.MeshStandardMaterial({ color, roughness: 0.9, metalness: 0.02, ...extra }));
  return MATERIAL_CACHE.get(key);
}
function addBox(parent, w, h, d, color, x, y, z, opts = {}) {
  const mesh = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), opts.material || standard(color, opts));
  mesh.position.set(x, y, z);
  if (opts.rotation) mesh.rotation.set(...opts.rotation);
  mesh.castShadow = true; mesh.receiveShadow = true;
  parent.add(mesh);
  return mesh;
}
function addRod(parent, a, b, radius, color, material) {
  const from = new THREE.Vector3(...a), to = new THREE.Vector3(...b), delta = new THREE.Vector3().subVectors(to, from);
  const key = String(radius);
  if (!ROD_GEOMETRIES.has(key)) ROD_GEOMETRIES.set(key, new THREE.CylinderGeometry(radius, radius, 1, 6));
  const mesh = new THREE.Mesh(ROD_GEOMETRIES.get(key), material || standard(color));
  mesh.position.copy(from).add(to).multiplyScalar(0.5);
  mesh.scale.y = Math.max(0.001, delta.length());
  mesh.quaternion.setFromUnitVectors(new THREE.Vector3(0, 1, 0), delta.normalize());
  mesh.castShadow = true;
  parent.add(mesh);
  return mesh;
}
function instance(parent, geometry, material, count, place) {
  const mesh = new THREE.InstancedMesh(geometry, material, count);
  const dummy = new THREE.Object3D();
  for (let i = 0; i < count; i++) { place(dummy, i); dummy.updateMatrix(); mesh.setMatrixAt(i, dummy.matrix); }
  mesh.castShadow = true; mesh.receiveShadow = true;
  mesh.frustumCulled = false;
  parent.add(mesh);
  return mesh;
}
function gradientTexture(night = false) {
  const canvas = document.createElement('canvas'); canvas.width = 8; canvas.height = 256;
  const ctx = canvas.getContext('2d'), g = ctx.createLinearGradient(0, 0, 0, 256);
  if (night) { g.addColorStop(0, '#0a1526'); g.addColorStop(0.55, '#1d2c46'); g.addColorStop(1, '#33445f'); }
  else { g.addColorStop(0, '#3f7fc4'); g.addColorStop(0.42, '#8ec0e4'); g.addColorStop(0.74, '#dbeaf6'); g.addColorStop(1, '#eef4fa'); }
  ctx.fillStyle = g; ctx.fillRect(0, 0, 8, 256);
  const texture = new THREE.CanvasTexture(canvas); texture.colorSpace = THREE.SRGBColorSpace; return texture;
}

/* ---------- Fahrer und Rennrad ---------- */
function makeRider() {
  const group = new THREE.Group();
  const tire = standard('#20262c', { roughness: 0.95 });
  const rim = standard('#d8dade', { metalness: 0.6, roughness: 0.3 });
  const frame = standard(PALETTE.jersey, { metalness: 0.4, roughness: 0.4 });
  const jersey = standard(PALETTE.jersey, { roughness: 0.6 });
  const shorts = standard(PALETTE.shorts, { roughness: 0.85 });
  const skin = standard(PALETTE.skin);
  const wheels = [];
  for (const z of [-0.52, 0.52]) {
    const spin = new THREE.Group();
    spin.position.set(0, 0.34, z);
    group.add(spin);
    const wheel = new THREE.Mesh(new THREE.TorusGeometry(0.34, 0.028, 6, 22), tire);
    wheel.rotation.y = Math.PI / 2;
    spin.add(wheel);
    const spokes = new THREE.InstancedMesh(new THREE.BoxGeometry(0.012, 0.64, 0.012), rim, 6);
    const dummy = new THREE.Object3D();
    for (let i = 0; i < 6; i++) { dummy.rotation.x = i * Math.PI / 6; dummy.updateMatrix(); spokes.setMatrixAt(i, dummy.matrix); }
    spin.add(spokes);
    const hub = new THREE.Mesh(new THREE.CylinderGeometry(0.045, 0.045, 0.09, 8), rim);
    hub.rotation.z = Math.PI / 2; spin.add(hub);
    wheels.push(spin);
  }
  const rear = [0, 0.34, 0.52], front = [0, 0.34, -0.52], crank = [0, 0.33, 0.03], saddle = [0, 0.86, 0.28], stem = [0, 0.86, -0.4], bar = [0, 0.84, -0.52];
  addRod(group, rear, crank, 0.03, PALETTE.jersey, frame); addRod(group, crank, front, 0.03, PALETTE.jersey, frame);
  addRod(group, rear, saddle, 0.028, PALETTE.jersey, frame); addRod(group, saddle, crank, 0.028, PALETTE.jersey, frame);
  addRod(group, saddle, stem, 0.028, PALETTE.jersey, frame); addRod(group, stem, front, 0.028, PALETTE.jersey, frame);
  addRod(group, saddle, stem, 0.02, PALETTE.jersey, frame);
  addRod(group, stem, bar, 0.03, '#2b333a');
  addRod(group, [0, 0.86, -0.52], [0.2, 0.8, -0.5], 0.022, '#2b333a');
  addRod(group, [0, 0.86, -0.52], [-0.2, 0.8, -0.5], 0.022, '#2b333a');
  const crankSpin = new THREE.Group(); crankSpin.position.set(0, 0.33, 0.03); group.add(crankSpin);
  for (const side of [-1, 1]) {
    addRod(crankSpin, [0, 0, 0], [side * 0.14, side * 0.16, 0], 0.02, '#8d979c');
    addBox(crankSpin, 0.09, 0.02, 0.05, '#20262c', side * 0.16, side * 0.17, 0);
  }
  const hips = new THREE.Mesh(new THREE.SphereGeometry(0.16, 8, 6), shorts); hips.position.set(0, 1.0, 0.16); group.add(hips);
  const torso = new THREE.Mesh(new THREE.CapsuleGeometry(0.15, 0.42, 4, 8), jersey); torso.position.set(0, 1.28, -0.05); torso.rotation.x = -1.08; group.add(torso);
  const head = new THREE.Mesh(new THREE.SphereGeometry(0.12, 10, 8), skin); head.position.set(0, 1.5, -0.36); group.add(head);
  const helmet = new THREE.Mesh(new THREE.SphereGeometry(0.135, 10, 6, 0, Math.PI * 2, 0, Math.PI * 0.6), standard('#f4f1e6'));
  helmet.position.set(0, 1.55, -0.36); group.add(helmet);
  for (const side of [-1, 1]) {
    addRod(group, [0, 1.36, -0.22], [side * 0.18, 1.12, -0.42], 0.055, PALETTE.jersey, jersey);
    addRod(group, [side * 0.18, 1.12, -0.42], [side * 0.2, 0.86, -0.52], 0.045, PALETTE.skin, skin);
  }
  const legs = [];
  for (const side of [-1, 1]) {
    const upper = new THREE.Mesh(new THREE.CylinderGeometry(0.07, 0.09, 0.44, 6), shorts);
    const lower = new THREE.Mesh(new THREE.CylinderGeometry(0.045, 0.06, 0.44, 6), skin);
    group.add(upper, lower);
    legs.push({ side, upper, lower });
  }
  const place = (mesh, p1, p2, len) => {
    const v1 = new THREE.Vector3(...p1), v2 = new THREE.Vector3(...p2), d = new THREE.Vector3().subVectors(v2, v1);
    mesh.position.copy(v1).add(v2).multiplyScalar(0.5);
    mesh.scale.y = Math.max(0.001, d.length() / len);
    mesh.quaternion.setFromUnitVectors(new THREE.Vector3(0, 1, 0), d.normalize());
  };
  group.userData.animate = (phase, cadence, speed) => {
    const spin = (speed || 0) / 3.6 * 0.04;
    wheels.forEach(w => { w.rotation.x -= spin; });
    const angle = (phase * Math.PI * 2 / 60) * Math.max(0, cadence || 0);
    crankSpin.rotation.x = -angle;
    for (const leg of legs) {
      const a = angle + (leg.side < 0 ? Math.PI : 0);
      place(leg.upper, [leg.side * 0.1, 0.98, 0.14], [leg.side * 0.1, 0.66 + Math.cos(a) * 0.15, 0.12 + Math.sin(a) * 0.26], 0.44);
      place(leg.lower, [leg.side * 0.1, 0.66 + Math.cos(a) * 0.15, 0.12 + Math.sin(a) * 0.26], [leg.side * 0.1, 0.36 + Math.cos(a) * 0.13, 0.1 + Math.sin(a) * 0.3], 0.44);
    }
  };
  return group;
}

/* ---------- Kacheln: Straße folgt der Kurve ---------- */
function tileRoad(group, rise, roadMat) {
  const index = buildIndex, rows = Math.max(2, Math.round(TILE / 5)), pos = [], idx = [];
  const length = Math.hypot(TILE, rise), tilt = Math.atan2(rise, TILE);
  for (let r = 0; r <= rows; r++) {
    const t = r / rows, z = -TILE * t, cx = curveX(index, TILE * t), y = rise * t;
    pos.push(cx - 3.5, y, z, cx + 3.5, y, z);
  }
  for (let r = 0; r < rows; r++) { const a = r * 2, b = a + 1, c = a + 2, d = a + 3; idx.push(a, c, b, b, c, d); }
  const geo = new THREE.BufferGeometry();
  geo.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  geo.setIndex(idx); geo.computeVertexNormals();
  const road = new THREE.Mesh(geo, roadMat);
  road.userData.curved = true; road.receiveShadow = true;
  group.add(road);
  const lineMat = standard(PALETTE.line, { emissive: '#6b6455', emissiveIntensity: 0.05 });
  instance(group, new THREE.BoxGeometry(0.12, 0.012, 2.2), lineMat, 12, (d, i) => {
    const t = (i + 0.5) / 12;
    d.position.set(curveX(index, TILE * t), rise * t + 0.01, -TILE * t);
    d.rotation.x = tilt;
  });
  const curbMat = standard(PALETTE.curb);
  for (const side of [-1, 1]) {
    instance(group, new THREE.BoxGeometry(0.4, 0.18, 5.2), curbMat, rows, (d, r) => {
      const t = (r + 0.5) / rows;
      d.position.set(curveX(index, TILE * t) + side * 3.7, rise * t + 0.09, -TILE * t);
      d.rotation.x = tilt;
    });
  }
  instance(group, new THREE.BoxGeometry(0.12, 0.9, 0.12), standard('#e9e6da'), 9, (d, i) => {
    const t = (i + 0.5) / 9;
    d.position.set(curveX(index, TILE * t) + 4.6, rise * t + 0.45, -TILE * t);
  });
  instance(group, new THREE.BoxGeometry(0.1, 1.0, 0.1), standard('#f0e2c8'), 9, (d, i) => {
    const t = (i + 0.5) / 9;
    d.position.set(curveX(index, TILE * t) - 4.6, rise * t + 0.5, -TILE * t);
  });
  const ground = new THREE.Mesh(new THREE.BoxGeometry(90, 0.1, length), standard(PALETTE.grass));
  ground.rotation.x = tilt;
  ground.position.set(0, rise / 2 - 0.2, -TILE / 2);
  ground.receiveShadow = true; ground.userData.curved = true;
  group.add(ground);
  return group;
}
function tileCity(group) {
  tileRoad(group, 0, standard(PALETTE.asphalt, { roughness: 0.95 }));
  const houseCount = 8, cols = PALETTE.house, roofs = PALETTE.roof;
  for (const side of [-1, 1]) {
    for (let i = 0; i < houseCount; i++) {
      const scale = 0.85 + ((i * 7 + (side > 0 ? 3 : 0)) % 5) * 0.12;
      const w = 6 * scale, h = 5.5 * scale, d = 7 * scale;
      const house = new THREE.Group();
      addBox(house, w, h, d, cols[(i + (side > 0 ? 2 : 0)) % cols.length], 0, h / 2, 0);
      const roof = new THREE.Mesh(new THREE.ConeGeometry(w * 0.78, 2.2 * scale, 4), standard(roofs[i % roofs.length]));
      roof.rotation.y = Math.PI / 4; roof.position.set(0, h + 1.05, 0); house.add(roof);
      addBox(house, 0.9, 1.7, 0.12, '#5d6b74', 0, 0.9, d / 2 + 0.05);
      house.position.set(side * (11 + (i % 2) * 3), 0, -8 - i * 26);
      house.rotation.y = side * 0.06 * (i % 3);
      group.add(house);
    }
    instance(group, new THREE.CylinderGeometry(0.07, 0.09, 4.2, 5), standard('#4c5a61'), 4, (d, i) => {
      d.position.set(side * 5.4, 2.1, -14 - i * 54);
    });
  }
  instance(group, new THREE.ConeGeometry(0.6, 3.4, 6), standard(PALETTE.leaf[0]), 10, (d, i) => {
    d.position.set((i % 2 ? 1 : -1) * (8.4 + (i % 3) * 0.6), 1.7, -4 - i * 21);
  });
  instance(group, new THREE.CylinderGeometry(0.12, 0.14, 1.2, 5), standard(PALETTE.trunk), 10, (d, i) => {
    d.position.set((i % 2 ? 1 : -1) * (8.4 + (i % 3) * 0.6), 0.6, -4 - i * 21);
  });
}
function tileForest(group) {
  tileRoad(group, 1.2, standard(PALETTE.asphalt, { roughness: 0.95 }));
  const leafMat = standard(PALETTE.leaf[1], { flatShading: true });
  const trunkMat = standard(PALETTE.trunk);
  for (const side of [-1, 1]) {
    instance(group, new THREE.ConeGeometry(1.5, 4.6, 6), leafMat, 14, (d, i) => {
      const t = (i + 0.5) / 14;
      d.position.set(side * (7.5 + (i % 4) * 1.5), 2.4 + 1.2 * t, -TILE * t);
      d.scale.setScalar(0.8 + (i % 3) * 0.24);
    });
    instance(group, new THREE.CylinderGeometry(0.16, 0.22, 1.3, 5), trunkMat, 14, (d, i) => {
      const t = (i + 0.5) / 14;
      d.position.set(side * (7.5 + (i % 4) * 1.5), 0.65 + 1.2 * t, -TILE * t);
    });
    instance(group, new THREE.BoxGeometry(0.12, 0.9, 2.4), standard('#a98a6a'), 9, (d, i) => {
      d.position.set(side * 5.4, 0.5, -10 - i * 24);
    });
  }
  instance(group, new THREE.ConeGeometry(16, 22, 5), standard(PALETTE.hill[1]), 3, (d, i) => {
    d.position.set(-22 - i * 8, 10, -30 - i * 62);
  });
}
function tileHills(group) {
  tileRoad(group, 6, standard(PALETTE.asphalt, { roughness: 0.95 }));
  const hillMat = standard(PALETTE.hill[0], { flatShading: true });
  for (const side of [-1, 1]) {
    instance(group, new THREE.ConeGeometry(18, 16 + (side > 0 ? 4 : 0), 5), hillMat, 3, (d, i) => {
      d.position.set(side * (26 + i * 10), 7, -18 - i * 70);
    });
    instance(group, new THREE.ConeGeometry(1.1, 3.2, 5), standard(PALETTE.leaf[2]), 6, (d, i) => {
      const t = (i + 0.5) / 6;
      d.position.set(side * (9 + (i % 2) * 2), 2 + 6 * t, -TILE * t);
    });
    instance(group, new THREE.BoxGeometry(2.4, 0.9, 0.9), standard(PALETTE.field), 4, (d, i) => {
      d.position.set(side * (14 + i), 0.35, -24 - i * 46);
    });
  }
}
/* v.266 Abwechslung im Wechsel (eine Kachel ≈ 29 s bei 27 km/h):
   Promenade → Hafen → Stadt → Sprint → Wald → Hügel. */
function tilePromenade(group) {
  tileRoad(group, 0, standard(PALETTE.asphalt, { roughness: 0.95 }));
  instance(group, new THREE.ConeGeometry(1.4, 4.4, 6), standard(PALETTE.leaf[0]), 12, (d, i) => {
    const t = (i + 0.5) / 12;
    d.position.set(-9 - (i % 3) * 1.2, 2.2, -TILE * t);
  });
  instance(group, new THREE.CylinderGeometry(0.16, 0.22, 1.3, 5), standard(PALETTE.trunk), 12, (d, i) => {
    const t = (i + 0.5) / 12;
    d.position.set(-9 - (i % 3) * 1.2, 0.65, -TILE * t);
  });
  instance(group, new THREE.BoxGeometry(1.6, 0.16, 0.6), standard('#c9b28f'), 10, (d, i) => {
    d.position.set(-5.4, 0.55, -12 - i * 20);
  });
  instance(group, new THREE.CylinderGeometry(0.09, 0.11, 4.4, 5), standard('#3b4248'), 8, (d, i) => {
    d.position.set(4.8, 2.2, -14 - i * 26);
  });
  const sea = new THREE.Mesh(new THREE.PlaneGeometry(30, TILE), standard(PALETTE.water, { roughness: 0.24, metalness: 0.3 }));
  sea.rotation.x = -Math.PI / 2; sea.position.set(-24, -0.22, -TILE / 2); group.add(sea);
}
function tileHarbor(group) {
  tileRoad(group, 0, standard(PALETTE.asphalt, { roughness: 0.95 }));
  const water = new THREE.Mesh(new THREE.PlaneGeometry(40, TILE), standard(PALETTE.water, { roughness: 0.22, metalness: 0.32 }));
  water.rotation.x = -Math.PI / 2; water.position.set(-28, -0.2, -TILE / 2); group.add(water);
  instance(group, new THREE.BoxGeometry(2.4, 1.1, 6), standard('#e8e3d6'), 6, (d, i) => {
    d.position.set(-12 - (i % 2) * 2, 0.55, -14 - i * 34);
  });
  instance(group, new THREE.BoxGeometry(1.2, 1.4, 3.4), standard('#c9613f'), 6, (d, i) => {
    d.position.set(-7.5, 0.7, -10 - i * 36);
  });
  instance(group, new THREE.CylinderGeometry(0.14, 0.2, 12, 5), standard('#7d8891'), 4, (d, i) => {
    d.position.set(-18, 6, -30 - i * 55);
  });
  instance(group, new THREE.BoxGeometry(6, 0.4, 1), standard('#8b9096'), 4, (d, i) => {
    d.position.set(-14, 11.6, -30 - i * 55);
  });
  for (const side of [-1, 1]) instance(group, new THREE.BoxGeometry(6, 4, 8), standard(side > 0 ? '#e3d3bb' : '#d8c7b2'), 4, (d, i) => {
    d.position.set(side * 11, 2, -18 - i * 52);
  });
}
function tileSprint(group) {
  tileRoad(group, 0, standard(PALETTE.asphalt, { roughness: 0.95 }));
  const n = 14;
  instance(group, new THREE.BoxGeometry(7, 0.02, 0.6), standard('#f4f2ea'), n, (d, i) => {
    d.position.set((i % 2 ? 1 : -1) * (i / n) * 3.4, 0.02, -TILE + 12);
  });
  instance(group, new THREE.BoxGeometry(0.6, 0.02, 0.6), standard('#20262c'), n, (d, i) => {
    d.position.set((i % 2 ? -1 : 1) * (i / n) * 3.4, 0.02, -TILE + 12);
  });
  instance(group, new THREE.CylinderGeometry(0.1, 0.1, 3.4, 5), standard('#f4f2ea'), 10, (d, i) => {
    d.position.set(i % 2 ? 4.6 : -4.6, 1.7, -TILE + 8);
  });
  for (const side of [-1, 1]) {
    const stand = new THREE.Group();
    addBox(stand, 4, 1.2, 14, '#dfe4e8', 0, 0.6, 0);
    stand.position.set(side * 10.5, 0, -TILE + 26); group.add(stand);
  }
}
function buildTile(type, index) {
  const group = new THREE.Group();
  buildIndex = index;
  if (type === 'stadt') tileCity(group);
  else if (type === 'wald') tileForest(group);
  else if (type === 'promenade') tilePromenade(group);
  else if (type === 'hafen') tileHarbor(group);
  else if (type === 'sprint') tileSprint(group);
  else tileHills(group);
  /* v.267: alle Objekte folgen der Kurve – nichts steht auf der Fahrbahn. */
  for (const o of group.children) {
    if (!o || !o.position || o.userData.curved) continue;
    o.position.x += curveX(index, -o.position.z);
    /* Sicherung: kein Objekt auf der Fahrbahn (halbe Breite 3,5 m + Rand). */
    if (Math.abs(o.position.x) < 4) { try { console.warn('FYF Ride: Objekt zu nah an der Fahrbahn (' + o.position.x.toFixed(2) + ' m, ' + type + ')'); } catch (e) {} }
  }
  const rise = type === 'huegel' ? 6 : type === 'wald' ? 1.2 : 0;
  group.userData.type = type;
  group.userData.rise = rise;
  group.userData.index = index;
  return group;
}

const QUALITY = {
  niedrig: { pixel: 1, shadows: false, shadow: 512, fog: [40, 160], far: 320 },
  mittel: { pixel: 1.25, shadows: true, shadow: 1024, fog: [60, 240], far: 460 },
  hoch: { pixel: 1.5, shadows: true, shadow: 2048, fog: [70, 320], far: 600 }
};

export function createRideCity(host, options = {}) {
  const canvas = host.querySelector('#fyf-city-canvas');
  if (!canvas) return { update() {}, setNight() {}, dispose() {} };
  let renderer;
  try { renderer = new THREE.WebGLRenderer({ canvas, antialias: true, alpha: true, powerPreference: 'high-performance' }); }
  catch (error) { host.classList.add('ride-city-fallback'); return { update() {}, setNight() {}, dispose() {} }; }
  try { renderer.setClearColor(0x000000, 0); } catch (e) {}
  let tier = QUALITY[options.quality] ? options.quality : 'mittel';
  const scene = new THREE.Scene();
  scene.fog = new THREE.Fog('#dfeaf2', 50, 210);
  const sky = new THREE.Mesh(new THREE.SphereGeometry(700, 24, 16), new THREE.MeshBasicMaterial({ map: gradientTexture(), side: THREE.BackSide, depthWrite: false, fog: false }));
  scene.add(sky);
  const camera = new THREE.PerspectiveCamera(55, 1, 0.1, 600);
  camera.position.set(0, 3.4, 9.5); camera.lookAt(0, 1.1, -26);
  const hemi = new THREE.HemisphereLight('#dfeaf7', '#6d7f6a', 2.4); scene.add(hemi);
  const sun = new THREE.DirectionalLight('#fff3dc', 2.1); sun.position.set(-40, 60, 30);
  sun.shadow.camera.left = -30; sun.shadow.camera.right = 30; sun.shadow.camera.top = 30; sun.shadow.camera.bottom = -30;
  sun.shadow.camera.near = 1; sun.shadow.camera.far = 160; sun.shadow.camera.updateProjectionMatrix(); sun.shadow.bias = -0.0006;
  scene.add(sun);
  /* v.264 Tempo: Handy höchstens 1,5 Pixel-Verhältnis, keine Schatten,
     kürzere Sichtweite – Ziel ≥ 30 FPS auf dem iPhone 12. */
  const mobile = (typeof matchMedia === 'function' && matchMedia('(max-width: 820px)').matches)
    || (navigator.maxTouchPoints > 1 && /iPhone|iPad|Android/i.test(navigator.userAgent));
  const applyQuality = () => {
    const q = QUALITY[tier] || QUALITY.mittel;
    const shadows = !!q.shadows && !mobile;
    renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 1.5, mobile ? 1.35 : q.pixel));
    renderer.shadowMap.enabled = shadows;
    renderer.shadowMap.type = THREE.PCFSoftShadowMap;
    renderer.outputColorSpace = THREE.SRGBColorSpace;
    renderer.toneMapping = THREE.ACESFilmicToneMapping;
    renderer.toneMappingExposure = mobile ? 1.08 : 1.02;
    scene.fog.near = q.fog[0] * (mobile ? 0.72 : 1);
    scene.fog.far = q.fog[1] * (mobile ? 0.62 : 1);
    camera.far = mobile ? Math.min(q.far, 330) : q.far; camera.updateProjectionMatrix();
    sun.castShadow = shadows;
    if (shadows && (!sun.shadow.map || sun.shadow.map.width !== q.shadow)) {
      if (sun.shadow.map) { sun.shadow.map.dispose(); sun.shadow.map = null; }
      sun.shadow.mapSize.set(q.shadow, q.shadow);
    }
    scene.traverse(o => { if (o.isMesh || o.isInstancedMesh) { o.castShadow = shadows; o.receiveShadow = shadows; } });
  };

  /* v.263 Stufenweiser Aufbau: erst die zwei Kacheln unter und vor dem Fahrer,
     der Rest (Bäume, Häuser, ferne Kacheln) kommt kurz danach dazu. */
  /* v.266 Wechsel alle 30–60 s: Promenade → Hafen → Stadt → Sprint → Wald → Hügel. */
  /* Qualität: auf dem Handy flachere Kurven (60 %), sonst volle Kurven. */
  curveAmp = (typeof matchMedia === 'function' && matchMedia('(max-width: 820px)').matches) ? 0.6 : 1;
  const types = ['promenade', 'hafen', 'stadt', 'sprint', 'wald', 'huegel'];
  const tiles = [];
  const addTile = index => {
    const type = types[index % types.length];
    const tile = buildTile(type, index);
    tile.position.z = -index * TILE + TILE;
    scene.add(tile);
    tiles.push(tile);
  };
  addTile(0); addTile(1);
  setTimeout(() => { for (let i = 2; i < TILE_COUNT; i++) addTile(i); }, 60);
  /* Wolken: erst kurz nach dem Start aufbauen (Ladezeit bleibt kurz). */
  const clouds = new THREE.Group(); scene.add(clouds);
  const buildClouds = () => {
    for (let i = 0; i < 7; i++) {
      const cloud = new THREE.Group();
      for (let j = 0; j < 3; j++) {
        const puff = new THREE.Mesh(new THREE.SphereGeometry(6 + j * 2.4, 7, 5), standard('#fdfbf4', { flatShading: true, roughness: 1 }));
        puff.position.set(j * 7 - 7, (j % 2) * 1.6, 0);
        puff.scale.y = 0.5;
        cloud.add(puff);
      }
      cloud.position.set(-60 + i * 22, 45 + (i % 3) * 8, -90 - i * 40);
      clouds.add(cloud);
    }
  };
  setTimeout(buildClouds, 700);
  /* Geschwindigkeitslinien erscheinen erst bei hohem Tempo. */
  const lines = instance(scene, new THREE.BoxGeometry(0.03, 0.03, 3.2), new THREE.MeshBasicMaterial({ color: '#ffffff', transparent: true, opacity: 0 }), 24, (d, i) => {
    d.position.set((i % 2 ? 1 : -1) * (4.4 + (i % 5) * 0.7), 0.4 + (i % 4) * 0.5, -6 - (i % 6) * 9);
  });
  const rider = makeRider(); scene.add(rider);
  const shadow = new THREE.Mesh(new THREE.PlaneGeometry(2.2, 3.4), new THREE.MeshBasicMaterial({ map: shadeTexture(), transparent: true, opacity: 0.45, depthWrite: false }));
  shadow.rotation.x = -Math.PI / 2; shadow.position.set(0, 0.02, 0.1); scene.add(shadow);

  const state = { distance: 0, speed: 0, cadence: 0, elapsed: 0, night: false, progress: 0, sl: 0 };
  let travelled = 0, frame = 0, destroyed = false, lastWidth = 0, lastHeight = 0, fps = 0, frames = 0, fpsAt = performance.now();
  /* Aktuelle Fahrbahn-Höhe an der Position des Fahrers (Kachel unter ihm). */
  const riderHeight = () => {
    if (!tiles.length) return 0;
    const tile = tiles.find(t => t.position.z <= 0.001 && t.position.z + TILE >= 0) || tiles[0];
    const local = clamp(-tile.position.z, 0, TILE);
    return (tile.userData.rise || 0) * (local / TILE);
  };
  const resize = () => {
    const w = Math.max(1, host.clientWidth), h = Math.max(1, host.clientHeight);
    if (w === lastWidth && h === lastHeight) return;
    lastWidth = w; lastHeight = h; renderer.setSize(w, h, false);
    camera.aspect = w / h; camera.updateProjectionMatrix();
  };
  const observer = typeof ResizeObserver === 'function' ? new ResizeObserver(resize) : null;
  if (observer) observer.observe(host); else window.addEventListener('resize', resize);
  function setNight(on) {
    state.night = !!on;
    sky.material.map.dispose(); sky.material.map = gradientTexture(state.night); sky.material.needsUpdate = true;
    scene.fog.color.set(state.night ? '#22304a' : '#dfeaf2');
    hemi.intensity = state.night ? 0.7 : 2.4; sun.intensity = state.night ? 0.5 : 2.1;
    hemi.color.set(state.night ? '#7f93b8' : '#dfeaf7');
    clouds.visible = !state.night;
  }
  function animate() {
    if (destroyed) return;
    frame = requestAnimationFrame(animate);
    resize();
    frames++; const stamp = performance.now();
    if (stamp - fpsAt > 500) { fps = Math.round(frames * 1000 / (stamp - fpsAt)); frames = 0; fpsAt = stamp; }
    const dt = Math.min(0.05, Math.max(0, (stamp - (animate.last || stamp)) / 1000));
    animate.last = stamp;
    const shift = Math.max(0, state.speed || 0) / 3.6 * dt;
    travelled += shift;
    for (const tile of tiles) {
      tile.position.z += shift;
      if (tile.position.z > TILE) tile.position.z -= TILE * TILE_COUNT;
    }
    const y = riderHeight();
    const tileUnder = tiles.find(t => t.position.z <= 0.001 && t.position.z + TILE >= 0) || tiles[0];
    const localUnder = clamp(-tileUnder.position.z, 0, TILE);
    const cx = curveX(tileUnder.userData.index || 0, localUnder);
    const ahead = curveX(tileUnder.userData.index || 0, Math.min(TILE, localUnder + 8));
    rider.position.set(cx, y + Math.sin(state.elapsed * 2.2) * 0.014, 0.2);
    rider.rotation.z = Math.sin(state.elapsed * 1.4) * 0.02;
    rider.rotation.y = -Math.atan2(ahead - cx, 8) * 0.7;
    rider.userData.animate(state.elapsed, state.cadence || 0, state.speed || 0);
    shadow.position.x = cx; shadow.position.y = y + 0.02;
    const speedFactor = clamp((state.speed || 0) / 45, 0, 1);
    camera.position.x += ((cx + Math.sin(state.elapsed * 0.24) * 0.35 + Math.sin(state.elapsed * 0.5) * 0.5 * speedFactor) - camera.position.x) * 0.045;
    camera.position.y += ((y + 3.4 + Math.sin(state.elapsed * 4.5) * 0.02 * speedFactor) - camera.position.y) * 0.08;
    camera.lookAt(cx * 0.35 + camera.position.x * 0.3, y + 1.1, -26);
    sky.position.set(camera.position.x * 0.4, 0, 0);
    clouds.rotation.y = Math.sin(state.elapsed * 0.03) * 0.04;
    clouds.children.forEach((c, i) => { c.position.x = -60 + i * 22 + Math.sin(state.elapsed * 0.05 + i) * 6; });
    lines.material.opacity = Math.max(0, speedFactor - 0.55) * 0.7;
    renderer.render(scene, camera);
  }
  resize(); applyQuality(); animate();
  loadAssets().then(assets => {
    if (destroyed || !assets) return;
    const t = assets.textures || {};
    if (t.asphalt) scene.traverse(o => { if (o.isMesh && o.material && o.material.color && o.material.color.getHex() === new THREE.Color(PALETTE.asphalt).getHex()) { o.material.map = t.asphalt; o.material.needsUpdate = true; } });
    if (t.sand) scene.traverse(o => { if (o.isMesh && o.material && o.material.color && o.material.color.getHex() === new THREE.Color(PALETTE.sand).getHex()) { o.material.map = t.sand; o.material.needsUpdate = true; } });
  }).catch(() => {});
  loadHDRI(renderer).then(env => {
    if (destroyed || !env) return;
    scene.environment = env;
    try { scene.background = env; scene.backgroundIntensity = 0.85; sky.visible = false; } catch (e) {}
  }).catch(() => {});
  try { window.__fitRideCurve = curveX; } catch (e) {}
  return {
    curve: (i, z) => curveX(i, z),
    update(next = {}) { Object.assign(state, next); },
    setNight,
    setQuality(name) { if (!QUALITY[name]) return; tier = name; applyQuality(); },
    quality: () => tier,
    fps: () => fps,
    dispose() {
      destroyed = true; cancelAnimationFrame(frame);
      if (observer) observer.disconnect(); else window.removeEventListener('resize', resize);
      scene.traverse(obj => { if (obj.geometry) obj.geometry.dispose(); if (obj.material) { const mats = Array.isArray(obj.material) ? obj.material : [obj.material]; mats.forEach(m => { if (m.map) m.map.dispose(); m.dispose(); }); } });
      renderer.dispose();
      MATERIAL_CACHE.clear(); ROD_GEOMETRIES.clear();
    }
  };
}

export function drawRideMinimap(canvas, progress = 0, night = false) {
  if (!canvas) return;
  const size = 176, dpr = Math.min(window.devicePixelRatio || 1, 2);
  if (canvas.width !== size * dpr) { canvas.width = size * dpr; canvas.height = size * dpr; }
  const ctx = canvas.getContext('2d'); ctx.setTransform(dpr, 0, 0, dpr, 0, 0); ctx.clearRect(0, 0, size, size);
  ctx.save(); ctx.beginPath(); ctx.arc(size / 2, size / 2, 81, 0, Math.PI * 2); ctx.clip();
  ctx.fillStyle = night ? '#1b2436' : '#dfe6d5'; ctx.fillRect(0, 0, size, size);
  ctx.strokeStyle = night ? 'rgba(255,255,255,.08)' : 'rgba(0,0,0,.07)'; ctx.lineWidth = 1;
  for (let i = 0; i < 5; i++) { ctx.beginPath(); ctx.moveTo(20 + i * 34, 0); ctx.lineTo(20 + i * 34, size); ctx.stroke(); ctx.beginPath(); ctx.moveTo(0, 25 + i * 30); ctx.lineTo(size, 25 + i * 30); ctx.stroke(); }
  /* Minikarte folgt den Kurven (seitlicher Versatz wie auf der Strecke). */
  const base = [[43, 153], [64, 136], [57, 117], [93, 103], [107, 81], [89, 64], [118, 42], [137, 23]];
  const route = base.map(([x, y], i) => [x + (CURVE_BOUNDS[i % TILE_COUNT] || 0) * 2.2, y]);
  ctx.lineCap = 'round'; ctx.lineJoin = 'round';
  ctx.strokeStyle = night ? 'rgba(255,255,255,.22)' : 'rgba(0,0,0,.18)'; ctx.lineWidth = 7;
  ctx.beginPath(); route.forEach(([x, y], i) => i ? ctx.lineTo(x, y) : ctx.moveTo(x, y)); ctx.stroke();
  ctx.strokeStyle = night ? '#ff8ad8' : '#2f6d4f'; ctx.lineWidth = 3; ctx.beginPath();
  const stop = Math.max(1, Math.floor((route.length - 1) * clamp(progress, 0, 1)) + 1);
  route.slice(0, stop).forEach(([x, y], i) => i ? ctx.lineTo(x, y) : ctx.moveTo(x, y)); ctx.stroke();
  const p = route[Math.min(route.length - 1, Math.floor(clamp(progress, 0, 0.999) * route.length))];
  ctx.fillStyle = night ? '#ff8ad8' : '#e24b38'; ctx.beginPath(); ctx.arc(p[0], p[1], 5, 0, Math.PI * 2); ctx.fill();
  ctx.restore();
  ctx.strokeStyle = night ? '#ff8ad8' : 'rgba(255,255,255,.9)'; ctx.lineWidth = 2; ctx.beginPath(); ctx.arc(size / 2, size / 2, 82, 0, Math.PI * 2); ctx.stroke();
}

export function drawRideElevation(canvas, heights, progress = 0, night = false) {
  if (!canvas || !Array.isArray(heights) || heights.length < 2) return;
  const w = Math.max(40, canvas.clientWidth || 320), h = Math.max(28, canvas.clientHeight || 48);
  const dpr = Math.min(window.devicePixelRatio || 1, 2);
  if (canvas.width !== Math.round(w * dpr) || canvas.height !== Math.round(h * dpr)) { canvas.width = Math.round(w * dpr); canvas.height = Math.round(h * dpr); }
  const ctx = canvas.getContext('2d'); if (!ctx) return;
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0); ctx.clearRect(0, 0, w, h);
  const min = Math.min(...heights), max = Math.max(...heights), span = Math.max(1, max - min), pad = 5;
  const px = i => pad + (i / (heights.length - 1)) * (w - pad * 2);
  const py = v => h - pad - ((v - min) / span) * (h - pad * 2);
  ctx.beginPath(); ctx.moveTo(px(0), h);
  heights.forEach((v, i) => ctx.lineTo(px(i), py(v)));
  ctx.lineTo(px(heights.length - 1), h); ctx.closePath();
  ctx.fillStyle = night ? 'rgba(255,138,216,.3)' : 'rgba(47,109,79,.24)'; ctx.fill();
  ctx.beginPath(); heights.forEach((v, i) => i ? ctx.lineTo(px(i), py(v)) : ctx.moveTo(px(i), py(v)));
  ctx.strokeStyle = night ? '#ff8ad8' : '#2f6d4f'; ctx.lineWidth = 2; ctx.lineJoin = 'round'; ctx.stroke();
  const stop = clamp(progress, 0, 1), t = stop * (heights.length - 1), i0 = Math.floor(t), i1 = Math.min(heights.length - 1, i0 + 1);
  const value = heights[i0] + (heights[i1] - heights[i0]) * (t - i0), cx = px(0) + stop * (w - pad * 2);
  ctx.strokeStyle = 'rgba(255,255,255,.55)'; ctx.lineWidth = 1;
  ctx.beginPath(); ctx.moveTo(cx, py(value)); ctx.lineTo(cx, h - pad); ctx.stroke();
  ctx.fillStyle = '#ffffff'; ctx.beginPath(); ctx.arc(cx, py(value), 4, 0, Math.PI * 2); ctx.fill();
}
