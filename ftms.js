/* Bikey Fit-Test – Hardware über Web Bluetooth (v.1).
   Trainer: Wahoo KICKR ROLLR, FTMS (Fitness Machine Service 0x1826).
     Lesen: Indoor Bike Data 0x2AD2 (Watt, Tritt, Tempo).
     Steuern: Control Point 0x2AD9 (Request Control, Zielwatt/ERG).
   Pulsgurt: Heart Rate Service 0x180D, Measurement 0x2A37 – separat koppeln.
   Kein eigener Powermeter-Code: der ROLLR reicht das ANT+-Powermeter durch
   (Wahoo-App: Power meter source = On-bike). Bikey liest immer nur den ROLLR. */
export const ftms = {
  device: null, server: null, dataChar: null, controlChar: null,
  hrDevice: null, hrServer: null, hrChar: null,
  state: { power: null, cadence: null, speed: null, hr: null, on: false },
  error: '', onDrop: null, onData: null
};
export function ftmsSupported() { return !!(navigator.bluetooth && navigator.bluetooth.requestDevice); }

function parseBikeData(dv) {
  const flags = dv.getUint16(0, true);
  let i = 2, out = {};
  if (flags & 1) { out.speed = dv.getUint16(i, true) / 100; i += 2; }
  if (flags & 2) { i += 2; }
  if (flags & 4) { out.cadence = dv.getUint16(i, true) / 2; i += 2; }
  if (flags & 8) { i += 2; }
  if (flags & 16) { i += 3; }
  if (flags & 32) { i += 2; }
  if (flags & 64) { out.power = dv.getInt16(i, true); i += 2; }
  if (flags & 128) { i += 2; }
  if (flags & 256) { i += 5; }
  if (flags & 512) { out.hr = dv.getUint8(i); i += 1; }
  return out;
}
function nameFilter(extra) { return { filters: [{ namePrefix: 'KICKR' }, { namePrefix: 'ROLLR' }, ...extra], optionalServices: ['fitness_machine', 'heart_rate'] }; }

export async function connectTrainer() {
  if (!ftmsSupported()) { ftms.error = 'Dieses Gerät kann kein Web Bluetooth (iPhone/Safari) – Demo-Modus nutzen.'; return false; }
  try {
    const device = await navigator.bluetooth.requestDevice(nameFilter([]));
    const server = await device.gatt.connect();
    const service = await server.getPrimaryService('fitness_machine');
    const dataChar = await service.getCharacteristic('indoor_bike_data');
    let controlChar = null;
    try { controlChar = await service.getCharacteristic('fitness_control_point'); } catch (e) { controlChar = null; }
    ftms.device = device; ftms.server = server; ftms.dataChar = dataChar; ftms.controlChar = controlChar;
    ftms.state.on = true; ftms.error = '';
    device.addEventListener('gattserverdisconnected', () => {
      ftms.state.on = false; ftms.dataChar = null; ftms.controlChar = null;
      if (typeof ftms.onDrop === 'function') ftms.onDrop();
    });
    const onValue = ev => {
      try {
        const dv = ev.target.value, v = parseBikeData(dv);
        if (v.power != null) ftms.state.power = v.power;
        if (v.cadence != null) ftms.state.cadence = v.cadence;
        if (v.speed != null) ftms.state.speed = v.speed;
        if (v.hr != null) ftms.state.hr = v.hr;
        if (typeof ftms.onData === 'function') ftms.onData(ftms.state);
      } catch (e) {}
    };
    dataChar.addEventListener('characteristicvaluechanged', onValue);
    try { await dataChar.startNotifications(); } catch (e) {}
    return true;
  } catch (e) { ftms.error = 'Rolle nicht verbunden: ' + (e && e.message ? e.message : e); return false; }
}
export async function connectStrap() {
  if (!ftmsSupported()) { ftms.error = 'Dieses Gerät kann kein Web Bluetooth (iPhone/Safari).'; return false; }
  try {
    const device = await navigator.bluetooth.requestDevice({ filters: [{ services: ['heart_rate'] }], optionalServices: ['heart_rate'] });
    const server = await device.gatt.connect();
    const service = await server.getPrimaryService('heart_rate');
    const hrChar = await service.getCharacteristic('heart_rate_measurement');
    ftms.hrDevice = device; ftms.hrServer = server; ftms.hrChar = hrChar;
    device.addEventListener('gattserverdisconnected', () => { ftms.hrChar = null; });
    hrChar.addEventListener('characteristicvaluechanged', ev => {
      try {
        const dv = ev.target.value, flags = dv.getUint8(0);
        ftms.state.hr = flags & 1 ? dv.getUint16(1, true) : dv.getUint8(1);
        if (typeof ftms.onData === 'function') ftms.onData(ftms.state);
      } catch (e) {}
    });
    await hrChar.startNotifications();
    return true;
  } catch (e) { ftms.error = 'Pulsgurt nicht verbunden: ' + (e && e.message ? e.message : e); return false; }
}
/* ERG: Zielwatt über den Control Point setzen (nur wenn unterstützt). */
export async function setErg(watts) {
  if (!ftms.controlChar) return false;
  try {
    await ftms.controlChar.writeValue(new Uint8Array([0x00]));
    await ftms.controlChar.writeValue(new Uint8Array([0x05, watts & 255, (watts >> 8) & 255]));
    return true;
  } catch (e) { ftms.error = 'ERG-Zielwatt nicht gesetzt: ' + (e && e.message ? e.message : e); return false; }
}
export function disconnectAll() {
  try { if (ftms.server && ftms.server.connected) ftms.server.disconnect(); } catch (e) {}
  try { if (ftms.hrServer && ftms.hrServer.connected) ftms.hrServer.disconnect(); } catch (e) {}
  ftms.state.on = false;
}
