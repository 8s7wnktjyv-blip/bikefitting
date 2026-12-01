/* FYF Ride – Asset-Lader (v.254).
   Liegen die Dateien aus ASSETS-LIZENZEN.md im Repo, werden sie genutzt.
   Fehlt eine Datei, bleibt die im Code erzeugte Grafik stehen – nichts bricht,
   nichts wird erzwungen, kein Fehler in der Konsole. */
import * as THREE from './vendor/three.module.js';

/* Mögliche Dateinamen je Textur (WebP zuerst, dann JPG, dann Rohname von ambientCG). */
const TEXTURES = {
  asphalt: ['vendor/tex/asphalt/asphalt_color.webp', 'vendor/tex/asphalt/asphalt_color.jpg', 'vendor/tex/asphalt/Asphalt012_Color.webp', 'vendor/tex/asphalt/Asphalt012_1K-JPG_Color.jpg'],
  asphaltNormal: ['vendor/tex/asphalt/asphalt_normal.webp', 'vendor/tex/asphalt/asphalt_normal.jpg', 'vendor/tex/asphalt/Asphalt012_1K-JPG_NormalGL.jpg'],
  asphaltRough: ['vendor/tex/asphalt/asphalt_rough.webp', 'vendor/tex/asphalt/asphalt_rough.jpg', 'vendor/tex/asphalt/Asphalt012_1K-JPG_Roughness.jpg'],
  paving: ['vendor/tex/paving/paving_color.webp', 'vendor/tex/paving/paving_color.jpg', 'vendor/tex/paving/PavingStones070_Color.webp'],
  sand: ['vendor/tex/sand/sand_color.webp', 'vendor/tex/sand/sand_color.jpg', 'vendor/tex/sand/Ground054_Color.webp'],
  concrete: ['vendor/tex/concrete/concrete_color.webp', 'vendor/tex/concrete/concrete_color.jpg', 'vendor/tex/concrete/Concrete034_Color.webp']
};

function head(url) {
  return fetch(url, { method: 'HEAD', cache: 'force-cache' }).then(r => r.ok).catch(() => false);
}
async function firstOf(list) {
  for (const url of list || []) { if (await head(url)) return url; }
  return null;
}
function loadTexture(url, repeat) {
  return new Promise(resolve => {
    if (!url) { resolve(null); return; }
    new THREE.TextureLoader().load(url, texture => {
      texture.colorSpace = THREE.SRGBColorSpace;
      texture.wrapS = texture.wrapT = THREE.RepeatWrapping;
      if (repeat) texture.repeat.set(repeat, repeat);
      texture.anisotropy = 4;
      resolve(texture);
    }, undefined, () => resolve(null));
  });
}

/* Ersatz-Texturen, wenn keine Dateien im Repo liegen (Wellen, Glanz, Boden-Schatten). */
export function waveTexture() {
  const canvas = document.createElement('canvas'); canvas.width = 256; canvas.height = 256;
  const ctx = canvas.getContext('2d');
  const grad = ctx.createLinearGradient(0, 0, 0, 256);
  grad.addColorStop(0, '#1f8b9a'); grad.addColorStop(0.55, '#166e80'); grad.addColorStop(1, '#0f5568');
  ctx.fillStyle = grad; ctx.fillRect(0, 0, 256, 256);
  for (let i = 0; i < 26; i++) {
    const y = (i / 26) * 256, w = 14 + (i % 4) * 6;
    ctx.strokeStyle = 'rgba(214,242,238,' + (0.06 + (i % 3) * 0.04) + ')';
    ctx.lineWidth = w / 6;
    ctx.beginPath();
    for (let x = 0; x <= 256; x += 8) ctx.lineTo(x, y + Math.sin((x / 256) * Math.PI * 4 + i) * 3.2);
    ctx.stroke();
  }
  const texture = new THREE.CanvasTexture(canvas);
  texture.wrapS = texture.wrapT = THREE.RepeatWrapping; texture.repeat.set(6, 24);
  texture.colorSpace = THREE.SRGBColorSpace;
  return texture;
}
export function glowTexture() {
  const canvas = document.createElement('canvas'); canvas.width = 128; canvas.height = 128;
  const ctx = canvas.getContext('2d');
  const grad = ctx.createRadialGradient(64, 64, 2, 64, 64, 62);
  grad.addColorStop(0, 'rgba(255,238,197,.95)'); grad.addColorStop(0.35, 'rgba(255,206,141,.5)'); grad.addColorStop(1, 'rgba(255,198,130,0)');
  ctx.fillStyle = grad; ctx.fillRect(0, 0, 128, 128);
  const texture = new THREE.CanvasTexture(canvas); texture.colorSpace = THREE.SRGBColorSpace;
  return texture;
}
export function shadeTexture() {
  const canvas = document.createElement('canvas'); canvas.width = 64; canvas.height = 64;
  const ctx = canvas.getContext('2d');
  const grad = ctx.createRadialGradient(32, 32, 2, 32, 32, 30);
  grad.addColorStop(0, 'rgba(0,0,0,.55)'); grad.addColorStop(1, 'rgba(0,0,0,0)');
  ctx.fillStyle = grad; ctx.fillRect(0, 0, 64, 64);
  return new THREE.CanvasTexture(canvas);
}

/* Lädt, was vorhanden ist. Fehlende Dateien kommen als null zurück. */
export async function loadAssets() {
  const out = { textures: {}, files: 0 };
  const keys = Object.keys(TEXTURES);
  for (const key of keys) {
    const url = await firstOf(TEXTURES[key]);
    if (!url) continue;
    const repeat = key === 'sand' ? 18 : key === 'paving' ? 8 : key === 'concrete' ? 6 : 12;
    const texture = await loadTexture(url, repeat);
    if (texture) { out.textures[key] = texture; out.files++; }
  }
  return out.files ? out : null;
}


/* HDRI als Umgebungslicht – nur wenn die Datei aus dem Workflow „Assets laden" da ist.
   Fehlt die Datei oder der RGBELoader, bleibt das Umgebungslicht aus dem Himmelsverlauf. */
export async function loadHDRI(renderer) {
  const url = await firstOf(['vendor/env/venice_sunset_1k.hdr', 'vendor/env/kloofendal_1k.hdr']);
  if (!url) return null;
  try {
    const { RGBELoader } = await import('./vendor/three/jsm/loaders/RGBELoader.js');
    const texture = await new Promise((ok, no) => new RGBELoader().load(url, ok, undefined, no));
    const pmrem = new THREE.PMREMGenerator(renderer);
    const env = pmrem.fromEquirectangular(texture).texture;
    pmrem.dispose(); texture.dispose();
    return env;
  } catch (e) { return null; }
}

/* glTF-Lader nur, wenn Modelle und Module vorhanden sind (Fahrer/Rad bleibt sonst im Code). */
export async function loadModel(url) {
  if (!url || !(await head(url))) return null;
  try {
    const [{ GLTFLoader }, { DRACOLoader }] = await Promise.all([
      import('./vendor/three/jsm/loaders/GLTFLoader.js'),
      import('./vendor/three/jsm/loaders/DRACOLoader.js')
    ]);
    const draco = new DRACOLoader();
    draco.setDecoderPath('vendor/three/jsm/libs/draco/');
    const loader = new GLTFLoader(); loader.setDRACOLoader(draco);
    const gltf = await new Promise((ok, no) => loader.load(url, ok, undefined, no));
    return gltf && gltf.scene ? gltf.scene : null;
  } catch (e) { return null; }
}
