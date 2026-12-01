import * as THREE from './vendor/three.module.js';
import { loadAssets, loadHDRI, waveTexture, glowTexture, shadeTexture } from './ride-assets.js';

const COLORS = ['#e7af9a', '#d58882', '#eccd9d', '#c7a4a0', '#9baaba', '#e4b585', '#cb9991'];
const NIGHT_WINDOWS = [];
const MATERIAL_CACHE = new Map();
const ROD_GEOMETRIES = new Map();
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));

function standard(color, extra = {}) {
  const key = `${color}:${JSON.stringify(extra)}`;
  if (!MATERIAL_CACHE.has(key)) MATERIAL_CACHE.set(key, new THREE.MeshStandardMaterial({ color, roughness: 0.8, metalness: 0.04, ...extra }));
  return MATERIAL_CACHE.get(key);
}
function addBox(parent, w, h, d, color, x, y, z, opts = {}) {
  const mesh = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), opts.material || standard(color, opts));
  mesh.position.set(x, y, z);
  if (opts.rotation) mesh.rotation.set(...opts.rotation);
  parent.add(mesh);
  return mesh;
}
function addRod(parent, a, b, radius, color, material) {
  const from = new THREE.Vector3(...a), to = new THREE.Vector3(...b), delta = new THREE.Vector3().subVectors(to, from);
  const key = String(radius);
  if (!ROD_GEOMETRIES.has(key)) ROD_GEOMETRIES.set(key, new THREE.CylinderGeometry(radius * 0.82, radius, 1, 6));
  const mesh = new THREE.Mesh(ROD_GEOMETRIES.get(key), material || standard(color));
  mesh.position.copy(from).add(to).multiplyScalar(0.5);
  mesh.scale.y = delta.length();
  mesh.quaternion.setFromUnitVectors(new THREE.Vector3(0, 1, 0), delta.normalize());
  parent.add(mesh);
  return mesh;
}
function roadHeight(z) {
  const a = Math.exp(-Math.pow((z + 120) / 34, 2));
  const b = Math.exp(-Math.pow((z + 380) / 34, 2));
  const c = Math.exp(-Math.pow((z + 640) / 34, 2));
  return Math.max(a, b, c) * 5.6;
}
function makeRoad() {
  const geo = new THREE.BufferGeometry(), pos = [], idx = [];
  const z0 = -660, z1 = 20, step = 3;
  for (let z = z0; z <= z1; z += step) {
    const y = roadHeight(z);
    pos.push(-7, y, z, 7, y, z);
  }
  const rows = Math.floor((z1 - z0) / step);
  for (let i = 0; i < rows; i++) {
    const a = i * 2, b = a + 1, c = a + 2, d = a + 3;
    idx.push(a, c, b, b, c, d);
  }
  geo.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  geo.setIndex(idx);
  geo.computeVertexNormals();
  const road = new THREE.Mesh(geo, standard('#30383c', { roughness: 1, side: THREE.DoubleSide }));
  road.receiveShadow = false;
  return road;
}
function makeCar(parent, x, z, color) {
  const car = new THREE.Group();
  addBox(car, 1.7, 0.56, 3.5, color, 0, 0.58, 0);
  addBox(car, 1.34, 0.48, 1.72, '#263944', 0, 1.05, -0.1, { material: standard('#263944', { metalness: 0.2, roughness: 0.32 }) });
  addBox(car, 0.32, 0.13, 0.05, '#ffe4a1', -0.53, 0.68, -1.77, { material: standard('#ffe4a1', { emissive: '#f8bd63', emissiveIntensity: 0.38 }) });
  addBox(car, 0.32, 0.13, 0.05, '#ffe4a1', 0.53, 0.68, -1.77, { material: standard('#ffe4a1', { emissive: '#f8bd63', emissiveIntensity: 0.38 }) });
  for (const wx of [-0.72, 0.72]) for (const wz of [-1.05, 1.05]) {
    const wheel = new THREE.Mesh(new THREE.CylinderGeometry(0.34, 0.34, 0.16, 9), standard('#15191b'));
    wheel.rotation.z = Math.PI / 2;
    wheel.position.set(wx, 0.35, wz);
    car.add(wheel);
  }
  car.position.set(x, 0, z);
  parent.add(car);
}
function makePalm(parent, x, z, scale = 1) {
  const group = new THREE.Group();
  group.position.set(x, 0, z);
  group.scale.setScalar(scale);
  addRod(group, [0, 0, 0], [0.12, 4.6, -0.1], 0.17, '#9b704a');
  const crown = [0.12, 4.55, -0.1];
  for (let i = 0; i < 8; i++) {
    const a = (i / 8) * Math.PI * 2;
    const end = [crown[0] + Math.sin(a) * 2.15, crown[1] - 0.65 + Math.cos(a) * 0.6, crown[2] + Math.cos(a) * 1.45];
    addRod(group, crown, end, 0.075, i % 2 ? '#37745a' : '#4d8962');
    for (let j = 1; j <= 3; j++) {
      const t = j / 4, bx = crown[0] + (end[0] - crown[0]) * t, by = crown[1] + (end[1] - crown[1]) * t, bz = crown[2] + (end[2] - crown[2]) * t;
      addRod(group, [bx, by, bz], [bx + Math.sign(end[0] - crown[0]) * 0.32, by - 0.38, bz + Math.sign(end[2] - crown[2]) * 0.26], 0.035, '#47805e');
    }
  }
  parent.add(group);
  return group;
}
function makeBuilding(parent, x, z, index) {
  const group = new THREE.Group();
  const w = 6 + (index % 3) * 1.5, d = 7 + (index % 2) * 2, h = 10 + (index % 5) * 3.8;
  const facade = COLORS[index % COLORS.length];
  addBox(group, w, h, d, facade, 0, h / 2, 0);
  addBox(group, w + 0.24, 0.28, d + 0.24, '#f4d2ad', 0, h * 0.72, 0);
  addBox(group, w + 0.42, 0.32, d + 0.42, '#f3d8b6', 0, 1.25, 0);
  addBox(group, w * 0.72, 1.3, d * 0.7, facade, 0, h + 0.72, 0);
  addBox(group, w * 0.42, 0.95, d * 0.42, '#e4b696', 0, h + 1.75, 0);
  const windowMat = standard('#ffe2b1', { emissive: '#ffc16f', emissiveIntensity: 0.12, roughness: 0.35 });
  NIGHT_WINDOWS.push(windowMat);
  const cols = Math.max(3, Math.floor(w / 1.1)), floors = Math.max(3, Math.floor(h / 2.1));
  const winGeo = new THREE.BoxGeometry(0.3, 0.62, 0.08), wins = new THREE.InstancedMesh(winGeo, windowMat, cols * floors);
  const dummy = new THREE.Object3D();
  let n = 0;
  for (let floor = 0; floor < floors; floor++) for (let col = 0; col < cols; col++) {
    dummy.position.set((col - (cols - 1) / 2) * (w / (cols + 0.4)), 1.65 + floor * 1.8, d / 2 + 0.06);
    dummy.updateMatrix(); wins.setMatrixAt(n++, dummy.matrix);
  }
  group.add(wins);
  if (index % 3 === 0) {
    const signCanvas = document.createElement('canvas'); signCanvas.width = 256; signCanvas.height = 64;
    const ctx = signCanvas.getContext('2d'); ctx.fillStyle = '#f7b56f'; ctx.fillRect(0, 0, 256, 64);
    ctx.fillStyle = '#402c3b'; ctx.font = 'bold 30px system-ui'; ctx.textAlign = 'center'; ctx.fillText(['SOLARA', 'MIRAGE', 'LUMA', 'PALM HOUSE'][index % 4], 128, 43);
    const sign = new THREE.Mesh(new THREE.PlaneGeometry(w * 0.6, 0.65), new THREE.MeshBasicMaterial({ map: new THREE.CanvasTexture(signCanvas), transparent: true }));
    sign.position.set(0, h * 0.56, d / 2 + 0.12);
    group.add(sign);
  }
  group.position.set(x, 0, z);
  parent.add(group);
}
function addStreetLamp(parent, x, z, nightMaterials) {
  addRod(parent, [x, 0, z], [x, 4.9, z], 0.075, '#30383a');
  addRod(parent, [x, 4.85, z], [x + (x < 0 ? 0.7 : -0.7), 5.05, z], 0.055, '#30383a');
  const lampMat = standard('#ffe7b0', { emissive: '#ffbf61', emissiveIntensity: 0.42 });
  nightMaterials.push(lampMat);
  const lamp = new THREE.Mesh(new THREE.SphereGeometry(0.22, 8, 6), lampMat);
  lamp.position.set(x + (x < 0 ? 0.7 : -0.7), 4.96, z);
  parent.add(lamp);
}
function addTrafficLight(parent, x, z, nightMaterials) {
  addRod(parent, [x, 0, z], [x, 5.2, z], 0.085, '#313b40');
  addRod(parent, [x, 5.1, z], [x + (x < 0 ? 1.5 : -1.5), 5.1, z], 0.065, '#313b40');
  for (let i = 0; i < 3; i++) {
    const mat = standard(['#fa5554', '#f2c657', '#62d38b'][i], { emissive: ['#f73737', '#f2b933', '#30d879'][i], emissiveIntensity: i === 2 ? 0.8 : 0.24 });
    nightMaterials.push(mat);
    const light = new THREE.Mesh(new THREE.SphereGeometry(0.13, 8, 6), mat);
    light.position.set(x + (x < 0 ? 1.5 : -1.5), 5.32 - i * 0.32, z);
    parent.add(light);
  }
}
function makeRider() {
  const group = new THREE.Group();
  const tire = standard('#14191d', { roughness: 0.95 });
  const rim = standard('#d9d7cf', { metalness: 0.62, roughness: 0.35 });
  const jersey = standard('#e46b4e', { roughness: 0.48 });
  const shorts = standard('#222e34', { roughness: 0.78 });
  const skin = standard('#d6a588');
  const frame = standard('#f0b46f', { metalness: 0.55, roughness: 0.35 });
  for (const z of [-0.95, 0.55]) {
    const wheel = new THREE.Mesh(new THREE.TorusGeometry(0.39, 0.035, 7, 24), tire);
    wheel.rotation.y = Math.PI / 2;
    wheel.position.set(0, 0.42, z);
    group.add(wheel);
    const hub = new THREE.Mesh(new THREE.CylinderGeometry(0.045, 0.045, 0.15, 8), rim);
    hub.rotation.z = Math.PI / 2;
    hub.position.set(0, 0.42, z);
    group.add(hub);
    for (let s = 0; s < 8; s++) {
      const a = s * Math.PI / 4;
      addRod(group, [0, 0.42, z], [0, 0.42 + Math.sin(a) * 0.35, z + Math.cos(a) * 0.35], 0.008, '#9ca9a8', rim);
    }
  }
  const rear = [0, 0.42, 0.55], front = [0, 0.42, -0.95], crank = [0, 0.48, 0.05], saddle = [0, 0.91, 0.34], stem = [0, 0.96, -0.68], bar = [0, 0.98, -0.86];
  addRod(group, rear, crank, 0.035, '#f0b46f', frame); addRod(group, crank, front, 0.035, '#f0b46f', frame);
  addRod(group, rear, saddle, 0.032, '#f0b46f', frame); addRod(group, saddle, crank, 0.032, '#f0b46f', frame);
  addRod(group, saddle, stem, 0.032, '#f0b46f', frame); addRod(group, stem, front, 0.032, '#f0b46f', frame);
  addRod(group, stem, bar, 0.035, '#303a40'); addRod(group, [0, 0.99, -0.9], [0.36, 0.94, -0.83], 0.026, '#303a40');
  addRod(group, [0, 0.99, -0.9], [-0.36, 0.94, -0.83], 0.026, '#303a40');
  const hips = new THREE.Mesh(new THREE.SphereGeometry(0.2, 10, 8), shorts); hips.position.set(0, 1.08, 0.18); group.add(hips);
  const torso = new THREE.Mesh(new THREE.CapsuleGeometry(0.18, 0.48, 4, 8), jersey); torso.position.set(0, 1.43, -0.03); torso.rotation.x = -0.48; group.add(torso);
  const head = new THREE.Mesh(new THREE.SphereGeometry(0.14, 10, 8), skin); head.position.set(0, 1.82, -0.27); group.add(head);
  const helmet = new THREE.Mesh(new THREE.SphereGeometry(0.16, 10, 6, 0, Math.PI * 2, 0, Math.PI * 0.58), standard('#f5c36c'));
  helmet.position.set(0, 1.88, -0.27); group.add(helmet);
  for (const side of [-1, 1]) {
    addRod(group, [0, 1.55, -0.13], [side * 0.22, 1.29, -0.47], 0.07, '#e46b4e', jersey);
    addRod(group, [side * 0.22, 1.29, -0.47], [side * 0.29, 0.98, -0.86], 0.05, '#d6a588', skin);
  }
  const legs = [];
  for (const side of [-1, 1]) {
    const upper = new THREE.Mesh(new THREE.CylinderGeometry(0.085, 0.105, 0.5, 7), shorts);
    const lower = new THREE.Mesh(new THREE.CylinderGeometry(0.05, 0.065, 0.48, 7), skin);
    group.add(upper, lower);
    legs.push({ side, upper, lower });
  }
  group.userData.animate = (phase, cadence) => {
    const angle = phase * (Math.PI * 2 / 60) * Math.max(0, cadence);
    for (const leg of legs) {
      const a = angle + (leg.side < 0 ? Math.PI : 0), knee = [leg.side * 0.12, 0.76 + Math.cos(a) * 0.12, 0.08 + Math.sin(a) * 0.27], ankle = [leg.side * 0.12, 0.46 + Math.cos(a) * 0.2, 0.06 - Math.sin(a) * 0.24];
      const hipPoint = [leg.side * 0.12, 1.06, 0.12];
      const setSegment = (mesh, p1, p2) => { const v1 = new THREE.Vector3(...p1), v2 = new THREE.Vector3(...p2), d = new THREE.Vector3().subVectors(v2, v1); mesh.position.copy(v1).add(v2).multiplyScalar(0.5); mesh.scale.y = d.length() / 0.5; mesh.quaternion.setFromUnitVectors(new THREE.Vector3(0, 1, 0), d.normalize()); };
      setSegment(leg.upper, hipPoint, knee); setSegment(leg.lower, knee, ankle);
    }
  };
  group.position.set(0, 0, 0.5);
  return group;
}
function gradientTexture(night = false) {
  const canvas = document.createElement('canvas'); canvas.width = 8; canvas.height = 256;
  const ctx = canvas.getContext('2d'), g = ctx.createLinearGradient(0, 0, 0, 256);
  if (night) { g.addColorStop(0, '#071526'); g.addColorStop(0.58, '#263655'); g.addColorStop(1, '#f18462'); }
  else { g.addColorStop(0, '#5184a0'); g.addColorStop(0.48, '#f59b72'); g.addColorStop(0.78, '#ffd196'); g.addColorStop(1, '#77999a'); }
  ctx.fillStyle = g; ctx.fillRect(0, 0, 8, 256);
  const texture = new THREE.CanvasTexture(canvas); texture.colorSpace = THREE.SRGBColorSpace; return texture;
}

/* v.253 Qualitätsstufen: Niedrig/Mittel/Hoch – Pixel-Verhältnis, Schatten, Sichtweite und Details. */
const QUALITY = {
  niedrig: { pixel: 1, shadows: false, shadow: 512, fog: [26, 170], far: 430 },
  mittel: { pixel: 1.25, shadows: true, shadow: 1024, fog: [38, 250], far: 620 },
  hoch: { pixel: 1.5, shadows: true, shadow: 2048, fog: [46, 330], far: 800 }
};
export function createRideCity(host, options = {}) {
  NIGHT_WINDOWS.length = 0;
  const canvas = host.querySelector('#fyf-city-canvas');
  if (!canvas) return { update() {}, setNight() {}, dispose() {} };
  let renderer;
  try { renderer = new THREE.WebGLRenderer({ canvas, antialias: true, alpha: true, powerPreference: 'high-performance' }); }
  catch (error) { host.classList.add('ride-city-fallback'); return { update() {}, setNight() {}, dispose() {} }; }
  /* Wichtig für iPhone/Safari: transparenter Hintergrund – der CSS-Sonnenuntergang
     scheint durch, wenn die 3D-Szene (noch) nichts zeichnet. Nie ein schwarzer Himmel. */
  try { renderer.setClearColor(0x000000, 0); } catch (e) {}
  let tier = QUALITY[options.quality] ? options.quality : 'mittel';
  let quality = QUALITY[tier];
  /* Wird nach dem Aufbau aufgerufen; setzt Bildrate, Schatten, Sichtweite und Detailtiefe. */
  const applyQuality = () => {
    quality = QUALITY[tier] || QUALITY.mittel;
    renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, quality.pixel));
    renderer.shadowMap.enabled = quality.shadows;
    renderer.shadowMap.type = THREE.PCFSoftShadowMap;
    renderer.outputColorSpace = THREE.SRGBColorSpace;
    renderer.toneMapping = THREE.ACESFilmicToneMapping;
    renderer.toneMappingExposure = 1.06;
    scene.fog.near = quality.fog[0]; scene.fog.far = quality.fog[1];
    camera.far = quality.far; camera.updateProjectionMatrix();
    sun.castShadow = quality.shadows;
    if (quality.shadows && (!sun.shadow.map || sun.shadow.map.width !== quality.shadow)) {
      if (sun.shadow.map) { sun.shadow.map.dispose(); sun.shadow.map = null; }
      sun.shadow.mapSize.set(quality.shadow, quality.shadow);
    }
    world.traverse(o => { if (o.isMesh || o.isInstancedMesh) { o.castShadow = quality.shadows; o.receiveShadow = quality.shadows; } });
    world.children.forEach(o => { if (o.userData && o.userData.lod != null) o.visible = !(tier === 'niedrig' && o.userData.lod > 1); });
  };
  const scene = new THREE.Scene();
  scene.fog = new THREE.Fog('#e29a76', 40, 300);
  const sky = new THREE.Mesh(new THREE.SphereGeometry(450, 28, 20), new THREE.MeshBasicMaterial({ map: gradientTexture(), side: THREE.BackSide, depthWrite: false }));
  sky.position.set(0, 45, -100); scene.add(sky);
  /* Umgebungslicht aus dem Himmelsverlauf (PMREM) – kein HDRI nötig, wirkt aber wie eins. */
  try {
    const envMap = gradientTexture(); envMap.mapping = THREE.EquirectangularReflectionMapping;
    const envScene = new THREE.Scene(); envScene.background = envMap;
    const pmrem = new THREE.PMREMGenerator(renderer);
    scene.environment = pmrem.fromScene(envScene, 0.08).texture;
    pmrem.dispose(); envMap.dispose();
  } catch (e) {}
  const camera = new THREE.PerspectiveCamera(58, 1, 0.1, 780);
  camera.position.set(0, 2.95, 7.6); camera.lookAt(0, 0.95, -26);
  const hemi = new THREE.HemisphereLight('#ffe6c1', '#344649', 2.15); scene.add(hemi);
  const sun = new THREE.DirectionalLight('#ffd093', 2.3); sun.position.set(-35, 48, 20);
  sun.shadow.camera.left = -34; sun.shadow.camera.right = 34; sun.shadow.camera.top = 34; sun.shadow.camera.bottom = -34;
  sun.shadow.camera.near = 1; sun.shadow.camera.far = 220; sun.shadow.camera.updateProjectionMatrix(); sun.shadow.bias = -0.0006;
  scene.add(sun);
  const nightMaterials = [];
  const world = new THREE.Group(); scene.add(world);
  const waveMap = waveTexture();
  const sandMat = standard('#d6b38a'), waterMat = standard('#1e8291', { roughness: 0.32, metalness: 0.24, map: waveMap });
  const sand = new THREE.Mesh(new THREE.PlaneGeometry(19, 900), sandMat); sand.rotation.x = -Math.PI / 2; sand.position.set(-16.4, -0.12, -310); world.add(sand);
  const sea = new THREE.Mesh(new THREE.PlaneGeometry(92, 900), waterMat); sea.rotation.x = -Math.PI / 2; sea.position.set(-48, -0.24, -310); world.add(sea);
  const promenade = new THREE.Mesh(new THREE.PlaneGeometry(1.8, 900), standard('#b99b84')); promenade.rotation.x = -Math.PI / 2; promenade.position.set(-7.75, 0.02, -310); world.add(promenade);
  const pavement = new THREE.Mesh(new THREE.PlaneGeometry(2.1, 900), standard('#9a8c7d')); pavement.rotation.x = -Math.PI / 2; pavement.position.set(7.9, 0.015, -310); world.add(pavement);
  const road = makeRoad(); world.add(road);
  for (let z = -650; z < 20; z += 9) {
    const y = roadHeight(z);
    addBox(world, 0.16, 0.035, 3.5, '#f2d69c', 0, y + 0.05, z, { material: standard('#f2d69c', { emissive: '#9e6937', emissiveIntensity: 0.07 }) });
    addBox(world, 0.08, 0.035, 5.5, '#eee2be', -6.58, y + 0.04, z, { material: standard('#eee2be') });
    addBox(world, 0.08, 0.035, 5.5, '#eee2be', 6.58, y + 0.04, z, { material: standard('#eee2be') });
  }
  for (let z = -15, i = 0; z > -640; z -= 23, i++) {
    const palm = makePalm(world, -10.5, z, 0.84 + (i % 3) * 0.08); if (palm) palm.userData.palm = i % 9;
    addStreetLamp(world, 8.8, z - 4, nightMaterials);
    if (i % 2 === 0) addStreetLamp(world, -8.9, z - 10, nightMaterials);
  }
  for (let i = 0, z = -24; z > -600; z -= 31, i++) makeBuilding(world, 14 + (i % 3) * 7, z, i);
  for (let i = 0, z = -36; z > -540; z -= 62, i++) makeBuilding(world, -148 - (i % 2) * 9, z, i + 3);
  for (let i = 0; i < 12; i++) makeCar(world, i % 2 ? 8.55 : -8.55, -16 - i * 42, ['#d86c52', '#e8c58e', '#59838a', '#d9d3c5'][i % 4]);
  for (const baseZ of [-120, -380]) {
    for (const side of [-1, 1]) {
      for (let z = baseZ - 28; z <= baseZ + 30; z += 8) {
        const y = roadHeight(z);
        addRod(world, [side * 6.95, y + 0.08, z], [side * 6.95, y + 1.28, z], 0.065, '#e9bf8e');
      }
      for (let z = baseZ - 28; z < baseZ + 30; z += 4) {
        addRod(world, [side * 6.95, roadHeight(z) + 1.2, z], [side * 6.95, roadHeight(z + 4) + 1.2, z + 4], 0.045, '#f2d09f');
      }
    }
    for (let x = -1; x <= 1; x += 2) for (let z = baseZ - 16; z <= baseZ + 16; z += 16) addRod(world, [x * 5.7, -0.08, z], [x * 5.7, roadHeight(z), z], 0.24, '#66777a');
  }
  addTrafficLight(world, -7.4, -48, nightMaterials); addTrafficLight(world, 7.4, -48, nightMaterials);
  /* Etappe 2: wehende Palmen, Sonnenglitzer auf dem Meer, Promenade, Pier, Kunst, Neon. */
  const palms = world.children.filter(o => o.userData && o.userData.palm != null);
  const glitter = new THREE.Mesh(new THREE.PlaneGeometry(150, 30), new THREE.MeshBasicMaterial({ map: glowTexture(), transparent: true, opacity: 0.55, blending: THREE.AdditiveBlending, depthWrite: false }));
  glitter.rotation.x = -Math.PI / 2; glitter.position.set(-72, 0.03, -160); world.add(glitter);
  for (let i = 0; i < 8; i++) {
    const z = -30 - i * 46, x = i % 2 ? -9.6 : -10.8;
    const umbrella = new THREE.Mesh(new THREE.ConeGeometry(1.6, 0.55, 12, 1, true), standard(i % 3 ? '#f2a894' : '#8fc7c1', { side: THREE.DoubleSide }));
    umbrella.position.set(x, 2.15, z); world.add(umbrella);
    addRod(world, [x, 0, z], [x, 2.05, z], 0.045, '#e6dbcc');
  }
  for (let i = 0; i < 16; i++) {
    const z = -24 - i * 29, x = i % 2 ? -5.3 : 5.5, walker = new THREE.Group();
    addRod(walker, [0, 0.45, 0], [0, 1.25, 0], 0.14, ['#3c4a54', '#7d5a4e', '#42586b'][i % 3]);
    const head = new THREE.Mesh(new THREE.SphereGeometry(0.14, 8, 6), standard('#d8ac8c'));
    head.position.set(0, 1.44, 0); walker.add(head);
    walker.position.set(x, 0, z); walker.userData.walker = i % 5; world.add(walker);
  }
  const pier = new THREE.Group();
  for (let i = 0; i < 24; i++) addBox(pier, 5.6, 0.18, 1.3, '#b79a7d', 0, 0.3, -i * 2.6);
  for (let i = 0; i < 7; i++) addRod(pier, [0, -2.4, -i * 9], [0, 0.3, -i * 9], 0.17, '#8a7362');
  pier.position.set(-38, 0, -150); world.add(pier);
  const neon = [];
  for (let i = 0; i < 6; i++) {
    const mat = standard(['#ff8ad4', '#8ff0ff', '#ffe08a'][i % 3], { emissive: ['#ff5cc4', '#48dfff', '#ffcf5c'][i % 3], emissiveIntensity: 0.22 });
    neon.push(mat);
    const strip = new THREE.Mesh(new THREE.PlaneGeometry(3.6, 0.42), mat);
    strip.position.set(i % 2 ? 12.6 : -12.6, 6.6 + (i % 3) * 1.5, -44 - i * 74);
    strip.rotation.y = i % 2 ? -Math.PI / 2.2 : Math.PI / 2.2;
    world.add(strip);
  }
  for (let i = 0; i < 4; i++) {
    const art = new THREE.Mesh(new THREE.IcosahedronGeometry(1.4 + (i % 2) * 0.7, 0), standard(['#e8b28f', '#b7cdd6', '#f0d7ab'][i % 3], { metalness: 0.35, roughness: 0.42 }));
    art.position.set(-11.6, 2.5, -52 - i * 64); world.add(art);
    addBox(world, 1.1, 0.5, 1.1, '#cbbfae', -11.6, 0.25, -52 - i * 64);
  }
  /* Boden-Abschattung unter dem Fahrer (SSAO-Ersatz, weich und billig). */
  const flux = new THREE.Mesh(new THREE.PlaneGeometry(2.6, 4.6), new THREE.MeshBasicMaterial({ map: shadeTexture(), transparent: true, opacity: 0.5, depthWrite: false }));
  flux.rotation.x = -Math.PI / 2; flux.position.set(0, 0.02, 0.55); scene.add(flux);
  const walkers = world.children.filter(o => o.userData && o.userData.walker != null);
  const sunBall = new THREE.Mesh(new THREE.SphereGeometry(5.2, 20, 14), new THREE.MeshBasicMaterial({ color: '#ffe0a0' }));
  sunBall.position.set(-52, 48, -190); world.add(sunBall);
  const rider = makeRider(); rider.scale.setScalar(1.06); scene.add(rider);
  /* LOD: ferne Häuserzeile nur ab Mittel (Niedrig spart Draw-Aufrufe). */
  world.children.forEach(o => { if (o.position && o.position.x < -60) o.userData.lod = 2; });
  const state = { distance: 0, speed: 0, cadence: 0, elapsed: 0, night: false, progress: 0 };
  let frame = 0, destroyed = false, lastWidth = 0, lastHeight = 0, fps = 0, frames = 0, fpsAt = performance.now(), composer = null, bloomPass = null;
  const resize = () => {
    const w = Math.max(1, host.clientWidth), h = Math.max(1, host.clientHeight);
    if (w === lastWidth && h === lastHeight) return;
    lastWidth = w; lastHeight = h; renderer.setSize(w, h, false); camera.aspect = w / h; camera.updateProjectionMatrix();
    if (composer) { try { composer.setSize(w, h); } catch (e) {} }
  };
  const observer = typeof ResizeObserver === 'function' ? new ResizeObserver(resize) : null;
  if (observer) observer.observe(host); else window.addEventListener('resize', resize);
  function setNight(on) {
    state.night = !!on;
    const night = state.night;
    sky.material.map.dispose(); sky.material.map = gradientTexture(night); sky.material.needsUpdate = true;
    scene.fog.color.set(night ? '#1b2b44' : '#e29a76');
    hemi.intensity = night ? 0.45 : 2.15; sun.intensity = night ? 0.22 : 2.3;
    NIGHT_WINDOWS.forEach(m => { m.emissiveIntensity = night ? 1.2 : 0.12; m.color.set(night ? '#ffcf91' : '#ffe2b1'); });
    nightMaterials.forEach(m => { m.emissiveIntensity = night ? 1.35 : 0.35; });
    sunBall.material.color.set(night ? '#ffd2a1' : '#ffe0a0');
    /* Nacht: nasse, spiegelnde Straße, Neon und weniger Glitzer auf dem Wasser. */
    road.material.roughness = night ? 0.2 : 1; road.material.metalness = night ? 0.34 : 0.04; road.material.needsUpdate = true;
    waterMat.roughness = night ? 0.16 : 0.32; waterMat.metalness = night ? 0.42 : 0.24; waterMat.needsUpdate = true;
    neon.forEach(m => { m.emissiveIntensity = night ? 1.7 : 0.22; });
  }
  function animate() {
    if (destroyed) return;
    frame = requestAnimationFrame(animate);
    resize();
    frames++; const stamp = performance.now();
    if (stamp - fpsAt > 500) { fps = Math.round(frames * 1000 / (stamp - fpsAt)); frames = 0; fpsAt = stamp; }
    world.position.z = (state.distance * 40) % 260;
    const rocking = Math.sin(state.elapsed * 2.4) * (state.cadence > 20 ? 0.018 : 0.004);
    const roadY = roadHeight(-world.position.z);
    rider.position.y = roadY + rocking;
    rider.rotation.y = Math.sin(state.elapsed * 0.37) * 0.018;
    if (rider.userData.animate) rider.userData.animate(state.elapsed, state.cadence || 0);
    const speedFactor = Math.min(1, Math.max(0, (state.speed || 0) / 42));
    const wobble = (Math.sin(state.elapsed * 5.1) * 0.012 + Math.sin(state.elapsed * 1.7) * 0.02) * speedFactor;
    camera.position.y += (2.95 + roadY + wobble - camera.position.y) * 0.05;
    camera.position.x += ((Math.sin(state.elapsed * 0.22) * 0.09 + Math.sin(state.elapsed * 0.42) * 0.3 * speedFactor) - camera.position.x) * 0.05;
    camera.lookAt(camera.position.x * 0.55, 0.95 + roadY + Math.sin(state.elapsed * 0.31) * 0.022, -26);
    if (waterMat.map) { waterMat.map.offset.y = (state.elapsed * 0.035) % 1; waterMat.map.offset.x = Math.sin(state.elapsed * 0.2) * 0.03; }
    palms.forEach((p, i) => { p.rotation.z = Math.sin(state.elapsed * 0.85 + i * 0.7) * 0.014; });
    walkers.forEach((w, i) => { w.position.z += Math.sin(state.elapsed * 0.6 + i) * 0.002; });
    glitter.material.opacity = (state.night ? 0.28 : 0.55) + Math.sin(state.elapsed * 1.6) * 0.06;
    if (composer) { try { composer.render(); } catch (e) { composer = null; renderer.render(scene, camera); } }
    else renderer.render(scene, camera);
  }
  /* Etappe 3: echtes Post-Processing (Bloom, SMAA) nur mit den Modulen aus dem Workflow
     „Assets laden". Fehlt ein Modul, bleibt die direkte Darstellung – nichts bricht.
     Auf iPhone/iPad (Hochformat, kleine Breite) bleibt es bewusst aus. */
  const setupPost = () => {
    if (tier === 'niedrig') return;
    if (typeof matchMedia === 'function' && matchMedia('(max-width: 820px)').matches) return;
    import('./vendor/three/jsm/postprocessing/EffectComposer.js').then(EC =>
      Promise.all([
        import('./vendor/three/jsm/postprocessing/RenderPass.js'),
        import('./vendor/three/jsm/postprocessing/UnrealBloomPass.js'),
        import('./vendor/three/jsm/postprocessing/OutputPass.js'),
        import('./vendor/three/jsm/postprocessing/SMAAPass.js')
      ]).then(([RP, UB, OP, SM]) => {
        if (destroyed) return;
        const pass = new EC.EffectComposer(renderer);
        pass.addPass(new RP.RenderPass(scene, camera));
        try { pass.addPass(new SM.SMAAPass(1, 1)); } catch (e) {}
        bloomPass = new UB.UnrealBloomPass(new THREE.Vector2(1, 1), tier === 'hoch' ? 0.68 : 0.45, 0.72, 0.72);
        pass.addPass(bloomPass);
        pass.addPass(new OP.OutputPass());
        composer = pass;
        try { composer.setSize(lastWidth || 1, lastHeight || 1); } catch (e) {}
      })).catch(() => { composer = null; });
  };
  setupPost();
  resize(); applyQuality(); animate();
  /* Asset-Lader: echte Texturen nur, wenn die Dateien im Repo liegen – sonst bleibt die erzeugte Grafik. */
  loadAssets().then(assets => {
    if (destroyed || !assets) return;
    const t = assets.textures || {};
    if (t.asphalt) { road.material.map = t.asphalt; road.material.roughness = 1; road.material.metalness = 0.02; road.material.needsUpdate = true; }
    if (t.asphaltNormal) { road.material.normalMap = t.asphaltNormal; road.material.normalScale = new THREE.Vector2(0.7, 0.7); road.material.needsUpdate = true; }
    if (t.asphaltRough) { road.material.roughnessMap = t.asphaltRough; road.material.needsUpdate = true; }
    if (t.sand) { sandMat.map = t.sand; sandMat.needsUpdate = true; }
    if (t.sandNormal) { sandMat.normalMap = t.sandNormal; sandMat.normalScale = new THREE.Vector2(0.4, 0.4); sandMat.needsUpdate = true; }
    if (t.paving) { pavement.material.map = t.paving; pavement.material.needsUpdate = true; }
    if (t.pavingNormal) { pavement.material.normalMap = t.pavingNormal; pavement.material.normalScale = new THREE.Vector2(0.5, 0.5); pavement.material.needsUpdate = true; }
    if (t.concrete) { promenade.material.map = t.concrete; promenade.material.needsUpdate = true; }
    if (t.concreteNormal) { promenade.material.normalMap = t.concreteNormal; promenade.material.normalScale = new THREE.Vector2(0.5, 0.5); promenade.material.needsUpdate = true; }
  }).catch(() => {});
  /* HDRI als Himmel und Umgebungslicht, wenn der Workflow sie geholt hat. */
  loadHDRI(renderer).then(env => {
    if (destroyed || !env) return;
    scene.environment = env;
    try { scene.background = env; scene.backgroundIntensity = 0.9; sky.visible = false; } catch (e) {}
  }).catch(() => {});
  return {
    update(next = {}) { Object.assign(state, next); },
    setNight,
    setQuality(name) {
      if (!QUALITY[name]) return;
      tier = name; applyQuality();
      if (bloomPass) { bloomPass.enabled = tier !== 'niedrig'; bloomPass.strength = tier === 'hoch' ? 0.68 : 0.45; }
      if (composer) { try { composer.setSize(lastWidth || 1, lastHeight || 1); } catch (e) {} }
    },
    quality: () => tier,
    fps: () => fps,
    dispose() {
      destroyed = true; cancelAnimationFrame(frame); if (observer) observer.disconnect(); else window.removeEventListener('resize', resize);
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
  ctx.fillStyle = night ? '#11172a' : '#18272c'; ctx.fillRect(0, 0, size, size);
  ctx.strokeStyle = 'rgba(255,255,255,.09)'; ctx.lineWidth = 1;
  for (let i = 0; i < 5; i++) { ctx.beginPath(); ctx.moveTo(20 + i * 34, 0); ctx.lineTo(20 + i * 34, size); ctx.stroke(); ctx.beginPath(); ctx.moveTo(0, 25 + i * 30); ctx.lineTo(size, 25 + i * 30); ctx.stroke(); }
  const route = [[43, 153], [64, 136], [57, 117], [93, 103], [107, 81], [89, 64], [118, 42], [137, 23]];
  ctx.lineCap = 'round'; ctx.lineJoin = 'round'; ctx.strokeStyle = 'rgba(255,255,255,.28)'; ctx.lineWidth = 7; ctx.beginPath(); route.forEach(([x, y], i) => i ? ctx.lineTo(x, y) : ctx.moveTo(x, y)); ctx.stroke();
  ctx.strokeStyle = night ? '#fb7de0' : '#ffb36d'; ctx.lineWidth = 3; ctx.beginPath();
  const stop = Math.max(1, Math.floor((route.length - 1) * clamp(progress, 0, 1)) + 1); route.slice(0, stop).forEach(([x, y], i) => i ? ctx.lineTo(x, y) : ctx.moveTo(x, y)); ctx.stroke();
  const p = route[Math.min(route.length - 1, Math.floor(clamp(progress, 0, 0.999) * route.length))];
  const goal = route[route.length - 1];
  ctx.fillStyle = night ? '#ee84df' : '#ffe1ad'; ctx.beginPath(); ctx.moveTo(goal[0], goal[1]); ctx.lineTo(goal[0] + 12, goal[1] + 3); ctx.lineTo(goal[0], goal[1] + 6); ctx.closePath(); ctx.fill();
  ctx.fillStyle = night ? '#ff9de7' : '#fff0c5'; ctx.shadowColor = ctx.fillStyle; ctx.shadowBlur = 12; ctx.beginPath(); ctx.arc(p[0], p[1], 5, 0, Math.PI * 2); ctx.fill(); ctx.restore();
  ctx.strokeStyle = night ? '#ee84df' : 'rgba(255,255,255,.82)'; ctx.lineWidth = 2; ctx.beginPath(); ctx.arc(size / 2, size / 2, 82, 0, Math.PI * 2); ctx.stroke();
}


/* Höhenprofil als schmale Linie mit aktueller Position (unten im Vollbild). */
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
  const fill = ctx.createLinearGradient(0, 0, 0, h);
  fill.addColorStop(0, night ? 'rgba(255,144,232,.4)' : 'rgba(255,186,119,.38)');
  fill.addColorStop(1, 'rgba(0,0,0,0)');
  ctx.beginPath(); ctx.moveTo(px(0), h);
  heights.forEach((v, i) => ctx.lineTo(px(i), py(v)));
  ctx.lineTo(px(heights.length - 1), h); ctx.closePath(); ctx.fillStyle = fill; ctx.fill();
  ctx.beginPath(); heights.forEach((v, i) => i ? ctx.lineTo(px(i), py(v)) : ctx.moveTo(px(i), py(v)));
  ctx.strokeStyle = night ? '#ff9de7' : '#ffc07d'; ctx.lineWidth = 2; ctx.lineJoin = 'round'; ctx.stroke();
  const stop = clamp(progress, 0, 1), t = stop * (heights.length - 1), i0 = Math.floor(t), i1 = Math.min(heights.length - 1, i0 + 1);
  const value = heights[i0] + (heights[i1] - heights[i0]) * (t - i0), cx = px(0) + stop * (w - pad * 2);
  ctx.strokeStyle = 'rgba(255,255,255,.4)'; ctx.lineWidth = 1;
  ctx.beginPath(); ctx.moveTo(cx, py(value)); ctx.lineTo(cx, h - pad); ctx.stroke();
  ctx.fillStyle = '#fff6e2'; ctx.shadowColor = ctx.fillStyle; ctx.shadowBlur = 10;
  ctx.beginPath(); ctx.arc(cx, py(value), 4, 0, Math.PI * 2); ctx.fill();
}
