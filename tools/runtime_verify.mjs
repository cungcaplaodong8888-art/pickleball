import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import { spawn } from 'node:child_process';
import { setTimeout as delay } from 'node:timers/promises';

const workspace = process.cwd();
const buildDir = path.join(workspace, 'build', 'web');
const artifactDir = path.join(workspace, 'artifacts', 'runtime');
const chromePath = 'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe';
const baseUrl = 'https://myhfcedurddjfkpketfg.supabase.co';
const anonKey =
  'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Im15aGZjZWR1cmRkamZrcGtldGZnIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzI2MzQzODMsImV4cCI6MjA4ODIxMDM4M30.1sO6XjTLfj2rjkvEvT1j4DL65CoriQlF-tEIEkdx9Lc';

const playerCreds = {
  email: 'runtime.player.20260415062931@example.com',
  password: 'Test123456!',
};

const ownerCreds = {
  email: 'runtime.owner.20260415062931@example.com',
  password: 'Test123456!',
};

const screenshotPaths = {
  player: path.join(artifactDir, 'player-match-list.png'),
  owner: path.join(artifactDir, 'owner-matches-log.png'),
  form: path.join(artifactDir, 'owner-create-room-upload.png'),
  loginPlayer: path.join(artifactDir, 'debug-login-player.png'),
  loginOwner: path.join(artifactDir, 'debug-login-owner.png'),
  ownerDashboard: path.join(artifactDir, 'debug-owner-dashboard.png'),
};

fs.mkdirSync(artifactDir, { recursive: true });
const logPath = path.join(artifactDir, 'runtime-verify.log');
fs.writeFileSync(logPath, '');

function log(...args) {
  const line = args
    .map((value) => (typeof value === 'string' ? value : JSON.stringify(value)))
    .join(' ');
  fs.appendFileSync(logPath, `${line}\n`);
  console.error(line);
}

function mimeFor(filePath) {
  const ext = path.extname(filePath).toLowerCase();
  switch (ext) {
    case '.html':
      return 'text/html; charset=utf-8';
    case '.js':
      return 'application/javascript; charset=utf-8';
    case '.json':
      return 'application/json; charset=utf-8';
    case '.css':
      return 'text/css; charset=utf-8';
    case '.png':
      return 'image/png';
    case '.jpg':
    case '.jpeg':
      return 'image/jpeg';
    case '.svg':
      return 'image/svg+xml';
    case '.wasm':
      return 'application/wasm';
    case '.ico':
      return 'image/x-icon';
    case '.ttf':
      return 'font/ttf';
    case '.otf':
      return 'font/otf';
    case '.woff':
      return 'font/woff';
    case '.woff2':
      return 'font/woff2';
    default:
      return 'application/octet-stream';
  }
}

function createServer(port = 0) {
  const server = http.createServer((req, res) => {
    const requestPath = decodeURIComponent((req.url || '/').split('?')[0]);
    const safePath = requestPath === '/' ? '/index.html' : requestPath;
    let filePath = path.normalize(path.join(buildDir, safePath));
    if (!filePath.startsWith(buildDir)) {
      res.writeHead(403);
      res.end('Forbidden');
      return;
    }
    if (!fs.existsSync(filePath) || fs.statSync(filePath).isDirectory()) {
      filePath = path.join(buildDir, 'index.html');
    }
    res.writeHead(200, { 'Content-Type': mimeFor(filePath) });
    fs.createReadStream(filePath).pipe(res);
  });
  return new Promise((resolve) => {
    server.listen(port, '127.0.0.1', () => {
      const address = server.address();
      resolve({
        server,
        port: typeof address === 'object' && address ? address.port : port,
      });
    });
  });
}

async function api(pathname, { method = 'GET', token, body } = {}) {
  const response = await fetch(`${baseUrl}${pathname}`, {
    method,
    headers: {
      apikey: anonKey,
      Authorization: token ? `Bearer ${token}` : `Bearer ${anonKey}`,
      'Content-Type': 'application/json',
      Prefer: 'return=representation',
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  const text = await response.text();
  let json;
  try {
    json = text ? JSON.parse(text) : null;
  } catch {
    json = text;
  }
  if (!response.ok) {
    throw new Error(`${method} ${pathname} failed: ${response.status} ${JSON.stringify(json)}`);
  }
  return json;
}

async function signIn({ email, password }) {
  return api('/auth/v1/token?grant_type=password', {
    method: 'POST',
    body: { email, password },
  });
}

async function ensureOwnerProfile(ownerToken) {
  const userInfo = await api('/auth/v1/user', { token: ownerToken });
  await api(`/rest/v1/profiles?id=eq.${userInfo.id}`, {
    method: 'PATCH',
    token: ownerToken,
    body: { role: 'owner', is_verified: true },
  });
  return userInfo.id;
}

function makeUnits(count, pricePerHour) {
  return Array.from({ length: count }, (_, index) => ({
    id: `${Date.now()}_${index + 1}`,
    name: `Sân ${index + 1}`,
    open_time: '06:00',
    close_time: '22:00',
    price_per_hour: pricePerHour,
    peak_prices: [],
  }));
}

async function insertCourt(ownerToken, ownerId, config) {
  const rows = await api('/rest/v1/courts', {
    method: 'POST',
    token: ownerToken,
    body: [{
      name: config.name,
      address: config.address,
      city: config.city,
      latitude: config.latitude,
      longitude: config.longitude,
      sub_court_count: 2,
      price_per_hour: 120000,
      open_time: '06:00',
      close_time: '22:00',
      image_url: config.imageUrl ?? null,
      owner_id: ownerId,
      units_data: makeUnits(2, 120000),
      created_at: new Date().toISOString(),
      is_active: true,
    }],
  });
  return rows[0];
}

async function insertMatch(ownerToken, config) {
  const rows = await api('/rest/v1/matches', {
    method: 'POST',
    token: ownerToken,
    body: [{
      host_id: config.hostId,
      court_id: config.courtId ?? null,
      match_time: config.matchTime.toISOString(),
      status: config.status,
      capacity: config.capacity,
      price_per_slot: 50000,
      metadata: {
        title: config.title,
        match_type: config.matchType,
        skill_level: config.skillLevel,
        notes: config.notes,
        ...(config.imageUrl ? { image_url: config.imageUrl } : {}),
      },
    }],
  });
  return rows[0];
}

async function seedRuntimeData() {
  log('Seeding runtime data...');
  const ownerAuth = await signIn(ownerCreds);
  await signIn(playerCreds);
  const ownerToken = ownerAuth.access_token;
  const ownerId = await ensureOwnerProfile(ownerToken);
  const stamp = Date.now();

  const courtWithImage = await insertCourt(ownerToken, ownerId, {
    name: `Runtime Court Image ${stamp}`,
    address: '1 Runtime Street',
    city: 'Bangkok',
    latitude: 13.7563,
    longitude: 100.5018,
    imageUrl: 'https://picsum.photos/seed/runtime-court-cover/1200/720',
  });

  const courtNoImage = await insertCourt(ownerToken, ownerId, {
    name: `Runtime Placeholder Court ${stamp}`,
    address: '2 Runtime Street',
    city: 'Bangkok',
    latitude: 13.758,
    longitude: 100.503,
    imageUrl: null,
  });

  const now = Date.now();
  await insertMatch(ownerToken, {
    hostId: ownerId,
    courtId: courtWithImage.id,
    matchTime: new Date(now + 60 * 60 * 1000),
    status: 'open',
    capacity: 4,
    title: `ROOM IMAGE PRIORITY ${stamp}`,
    matchType: 'Competitive',
    skillLevel: 'Khá',
    notes: 'metadata.image_url should win',
    imageUrl: 'https://picsum.photos/seed/runtime-room-cover/1200/720',
  });

  await insertMatch(ownerToken, {
    hostId: ownerId,
    courtId: courtWithImage.id,
    matchTime: new Date(now + 2 * 60 * 60 * 1000),
    status: 'in_progress',
    capacity: 4,
    title: `COURT IMAGE FALLBACK ${stamp}`,
    matchType: 'Giao lưu',
    skillLevel: 'Trung bình',
    notes: 'court.image_url should be used',
    imageUrl: null,
  });

  return {
    ownerId,
    stamp,
    courtNoImageId: courtNoImage.id,
  };
}

function launchChrome(startUrl, debuggingPort) {
  const userDataDir = path.join(os.tmpdir(), `pickleball-runtime-${Date.now()}`);
  fs.mkdirSync(userDataDir, { recursive: true });
  const chrome = spawn(
    chromePath,
    [
      '--headless=new',
      '--disable-gpu',
      '--hide-scrollbars',
      '--force-device-scale-factor=1',
      '--window-size=1440,1800',
      `--remote-debugging-port=${debuggingPort}`,
      `--user-data-dir=${userDataDir}`,
      startUrl,
    ],
    { stdio: 'ignore' },
  );
  return { chrome, userDataDir };
}

async function getWebSocketDebuggerUrl(debuggingPort) {
  for (let attempt = 0; attempt < 50; attempt += 1) {
    try {
      const response = await fetch(`http://127.0.0.1:${debuggingPort}/json/version`);
      const json = await response.json();
      if (json.webSocketDebuggerUrl) return json.webSocketDebuggerUrl;
    } catch {}
    await delay(200);
  }
  throw new Error('Chrome remote debugging endpoint not available');
}

class CdpClient {
  constructor(wsUrl) {
    this.ws = new WebSocket(wsUrl);
    this.id = 0;
    this.pending = new Map();
    this.events = [];
    this.ws.onmessage = (event) => {
      const payload = JSON.parse(event.data);
      if (payload.id) {
        const entry = this.pending.get(payload.id);
        if (!entry) return;
        this.pending.delete(payload.id);
        if (payload.error) {
          entry.reject(new Error(JSON.stringify(payload.error)));
        } else {
          entry.resolve(payload.result);
        }
        return;
      }
      this.events.push(payload);
    };
  }

  async open() {
    if (this.ws.readyState === WebSocket.OPEN) return;
    await new Promise((resolve, reject) => {
      this.ws.addEventListener('open', resolve, { once: true });
      this.ws.addEventListener('error', reject, { once: true });
    });
  }

  send(method, params = {}, sessionId) {
    const id = ++this.id;
    return new Promise((resolve, reject) => {
      this.pending.set(id, { resolve, reject });
      this.ws.send(JSON.stringify({ id, method, params, ...(sessionId ? { sessionId } : {}) }));
    });
  }

  async close() {
    this.ws.close();
  }
}

async function attachToPage(cdp) {
  await cdp.send('Target.setDiscoverTargets', { discover: true });
  const { targetInfos } = await cdp.send('Target.getTargets');
  const pageTarget = targetInfos.find((target) => target.type === 'page');
  if (!pageTarget) throw new Error('No page target found');
  const { sessionId } = await cdp.send('Target.attachToTarget', {
    targetId: pageTarget.targetId,
    flatten: true,
  });
  const sessionSend = (method, params = {}) => cdp.send(method, params, sessionId);
  return { sessionId, sessionSend };
}

async function waitForLoad(sessionSend, ms = 2500) {
  await sessionSend('Page.enable');
  await sessionSend('Runtime.enable');
  await delay(ms);
}

async function evalJs(sessionSend, expression) {
  const result = await sessionSend('Runtime.evaluate', {
    expression,
    awaitPromise: true,
    returnByValue: true,
  });
  return result?.result?.value;
}

async function click(sessionSend, x, y) {
  await sessionSend('Input.dispatchMouseEvent', {
    type: 'mousePressed',
    x,
    y,
    button: 'left',
    clickCount: 1,
  });
  await sessionSend('Input.dispatchMouseEvent', {
    type: 'mouseReleased',
    x,
    y,
    button: 'left',
    clickCount: 1,
  });
  await delay(250);
}

async function typeText(sessionSend, text) {
  await sessionSend('Input.insertText', { text });
  await delay(150);
}

async function pressEnter(sessionSend) {
  await sessionSend('Input.dispatchKeyEvent', {
    type: 'keyDown',
    key: 'Enter',
    code: 'Enter',
    windowsVirtualKeyCode: 13,
    nativeVirtualKeyCode: 13,
  });
  await sessionSend('Input.dispatchKeyEvent', {
    type: 'keyUp',
    key: 'Enter',
    code: 'Enter',
    windowsVirtualKeyCode: 13,
    nativeVirtualKeyCode: 13,
  });
  await delay(250);
}

async function pressEscape(sessionSend) {
  await sessionSend('Input.dispatchKeyEvent', {
    type: 'keyDown',
    key: 'Escape',
    code: 'Escape',
    windowsVirtualKeyCode: 27,
    nativeVirtualKeyCode: 27,
  });
  await sessionSend('Input.dispatchKeyEvent', {
    type: 'keyUp',
    key: 'Escape',
    code: 'Escape',
    windowsVirtualKeyCode: 27,
    nativeVirtualKeyCode: 27,
  });
  await delay(250);
}

async function screenshot(sessionSend, outputPath) {
  const { data } = await sessionSend('Page.captureScreenshot', {
    format: 'png',
    captureBeyondViewport: true,
    fromSurface: true,
  });
  fs.writeFileSync(outputPath, Buffer.from(data, 'base64'));
}

async function getViewport(sessionSend) {
  return evalJs(sessionSend, '({ width: window.innerWidth, height: window.innerHeight, dpr: window.devicePixelRatio })');
}

async function enableAccessibility(sessionSend) {
  const result = await evalJs(
    sessionSend,
    `
    (() => {
      const el = document.querySelector('flt-semantics-placeholder');
      if (!el) return { ok: false, reason: 'placeholder-missing' };
      el.focus();
      el.click();
      el.dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true }));
      el.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', bubbles: true }));
      return { ok: true, label: el.getAttribute('aria-label') };
    })();
    `,
  );
  log('Accessibility toggle:', result);
}

async function loginWithCoordinates(sessionSend, creds, debugPath) {
  await waitForLoad(sessionSend, 3500);
  await screenshot(sessionSend, debugPath);
  const viewport = await getViewport(sessionSend);
  log('Viewport:', viewport);
  await enableAccessibility(sessionSend);
  await delay(1500);
  const pageProbe = await evalJs(
    sessionSend,
    `({
      text: document.body.innerText.slice(0, 1200),
      html: document.body.innerHTML.slice(0, 1200),
      buttons: Array.from(document.querySelectorAll('button, [role="button"]')).map((el) => (el.innerText || el.textContent || '').trim()).slice(0, 20),
      inputs: document.querySelectorAll('input').length,
      textareas: document.querySelectorAll('textarea').length
    })`,
  );
  log('Login probe:', pageProbe);
  await clickAria(sessionSend, 'Email');
  await typeText(sessionSend, creds.email);
  await clickAria(sessionSend, 'Password');
  await typeText(sessionSend, creds.password);
  await pressEnter(sessionSend);
  await delay(6000);
}

async function gotoRoute(sessionSend, route) {
  await evalJs(
    sessionSend,
    `window.location.hash = ${JSON.stringify(route)}; 'ok';`,
  );
  await delay(3000);
}

async function clickText(sessionSend, text) {
  const escaped = JSON.stringify(text);
  const found = await evalJs(
    sessionSend,
    `
    (() => {
      const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_ELEMENT);
      while (walker.nextNode()) {
        const el = walker.currentNode;
        const value = (el.innerText || el.textContent || '').trim();
        if (value === ${escaped} || value.includes(${escaped})) {
          const rect = el.getBoundingClientRect();
          if (rect.width > 0 && rect.height > 0) {
            return { x: rect.left + rect.width / 2, y: rect.top + rect.height / 2 };
          }
        }
      }
      return null;
    })();
    `,
  );
  if (!found) {
    throw new Error(`Text not found: ${text}`);
  }
  await click(sessionSend, found.x, found.y);
}

async function clickTextDom(sessionSend, text) {
  const escaped = JSON.stringify(text);
  const clicked = await evalJs(
    sessionSend,
    `
    (() => {
      const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_ELEMENT);
      while (walker.nextNode()) {
        const el = walker.currentNode;
        const value = (el.innerText || el.textContent || '').trim();
        if (value === ${escaped} || value.includes(${escaped})) {
          el.click();
          return true;
        }
      }
      return false;
    })();
    `,
  );
  if (!clicked) {
    throw new Error(`DOM text not found: ${text}`);
  }
}

async function clickAria(sessionSend, label) {
  const escaped = JSON.stringify(label);
  const found = await evalJs(
    sessionSend,
    `
    (() => {
      const nodes = Array.from(document.querySelectorAll('[aria-label]'));
      const target = nodes.find((el) => {
        const value = (el.getAttribute('aria-label') || '').trim();
        return value === ${escaped} || value.includes(${escaped});
      });
      if (!target) return null;
      const rect = target.getBoundingClientRect();
      return { x: rect.left + rect.width / 2, y: rect.top + rect.height / 2 };
    })();
    `,
  );
  if (!found) {
    throw new Error(`Aria label not found: ${label}`);
  }
  await click(sessionSend, found.x, found.y);
}

async function createPlaceholderRoom(sessionSend, stamp) {
  const viewport = await getViewport(sessionSend);
  const candidates = [
    { x: 0.968, y: 0.968 },
    { x: 0.948, y: 0.968 },
    { x: 0.968, y: 0.944 },
    { x: 0.932, y: 0.952 },
  ];

  for (const candidate of candidates) {
    await pressEscape(sessionSend);
    await delay(250);
    await click(sessionSend, viewport.width * candidate.x, viewport.height * candidate.y);
    await delay(1800);

    const modalProbe = await evalJs(
      sessionSend,
      `(() => {
        const text = (document.body.innerText || '').toLowerCase();
        return {
          matched:
            text.includes('launch game room') ||
            text.includes('update settings') ||
            text.includes('room title') ||
            text.includes('room cover') ||
            text.includes('choose a room image'),
          text: text.slice(0, 2000),
        };
      })()`,
    );

    log('Owner create probe:', { candidate, modalProbe });

    if (!modalProbe?.matched) {
      continue;
    }

    await screenshot(sessionSend, screenshotPaths.form);
    try {
      await clickTextDom(sessionSend, 'Launch Game Room');
    } catch {
      await click(sessionSend, viewport.width * 0.5, viewport.height * 0.925);
    }
    await delay(10000);
    return;
  }

  throw new Error('Could not open create-room modal from owner dashboard');
  try {
    await clickTextDom(sessionSend, 'TẠO PHÒNG GAME MỚI');
  } catch {
    try {
      await clickTextDom(sessionSend, 'Tạo phòng game mới');
    } catch {
      await click(sessionSend, viewport.width * 0.965, viewport.height * 0.93);
    }
  }
  await delay(1800);
  await screenshot(sessionSend, screenshotPaths.form);
  try {
    await clickTextDom(sessionSend, 'Launch Game Room');
  } catch {
    await click(sessionSend, viewport.width * 0.5, viewport.height * 0.925);
  }
  await delay(10000);
}

async function openBrowser(baseAppUrl) {
  const debuggingPort = 9200 + Math.floor(Math.random() * 400);
  const { chrome } = launchChrome(`${baseAppUrl}/#/login`, debuggingPort);
  const wsUrl = await getWebSocketDebuggerUrl(debuggingPort);
  const cdp = new CdpClient(wsUrl);
  await cdp.open();
  const { sessionSend } = await attachToPage(cdp);
  return { chrome, cdp, sessionSend };
}

async function run() {
  log('Starting local server...');
  const { server, port } = await createServer();
  const baseAppUrl = `http://127.0.0.1:${port}`;
  log(`Local server ready on ${baseAppUrl}`);
  const seed = await seedRuntimeData();
  log('Runtime data seeded:', seed);
  let chrome;
  let cdp;
  try {
    log('Connecting to Chrome CDP for owner...');
    let sessionSend;
    ({ chrome, cdp, sessionSend } = await openBrowser(baseAppUrl));
    log('Chrome CDP attached');

    log('Logging in as owner...');
    await loginWithCoordinates(sessionSend, ownerCreds, screenshotPaths.loginOwner);
    await gotoRoute(sessionSend, '/home/owner-dashboard');
    await delay(4000);
    await sessionSend('Page.reload', { ignoreCache: true });
    await delay(8000);
    await enableAccessibility(sessionSend);
    await delay(1200);
    const ownerViewport = await getViewport(sessionSend);
    await click(sessionSend, ownerViewport.width * 0.83, ownerViewport.height * 0.044);
    await delay(6000);
    await screenshot(sessionSend, screenshotPaths.owner);
    await createPlaceholderRoom(sessionSend, seed.stamp);
    await delay(2500);
    await screenshot(sessionSend, screenshotPaths.form);
    log('Owner screenshots saved');

    await cdp.close();
    chrome.kill('SIGKILL');
    cdp = null;
    chrome = null;

    log('Connecting to Chrome CDP for player...');
    ({ chrome, cdp, sessionSend } = await openBrowser(baseAppUrl));
    log('Chrome CDP attached');

    log('Logging in as player...');
    await loginWithCoordinates(sessionSend, playerCreds, screenshotPaths.loginPlayer);
    await gotoRoute(sessionSend, '/home');
    const viewport = await getViewport(sessionSend);
    await click(sessionSend, viewport.width * 0.5, viewport.height * 0.965);
    await delay(15000);
    await screenshot(sessionSend, screenshotPaths.player);
    log('Player screenshot saved');

    console.log(JSON.stringify({
      ok: true,
      screenshots: screenshotPaths,
      seed,
    }, null, 2));
  } finally {
    try {
      if (cdp) await cdp.close();
    } catch {}
    try {
      chrome.kill('SIGKILL');
    } catch {}
    await new Promise((resolve) => server.close(resolve));
  }
}

run().catch((error) => {
  log('ERROR', error?.stack || error?.message || String(error));
  process.exitCode = 1;
});
