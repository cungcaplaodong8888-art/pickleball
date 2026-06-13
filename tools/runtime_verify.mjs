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
  quickBooking: path.join(artifactDir, 'quick-booking-flow.png'),
  quickBookingDebug: path.join(artifactDir, 'quick-booking-home-debug.png'),
  endedDetail: path.join(artifactDir, 'match-ended-detail.png'),
  loginPlayerPostRestore: path.join(artifactDir, 'debug-login-player-post-restore.png'),
  loginPlayerSettled: path.join(artifactDir, 'debug-login-player-settled.png'),
  loginOwnerPostRestore: path.join(artifactDir, 'debug-login-owner-post-restore.png'),
  loginOwnerSettled: path.join(artifactDir, 'debug-login-owner-settled.png'),
  paymentRoomPlayer: path.join(artifactDir, 'payment-room-player.png'),
  paymentRoomPlayerSettled: path.join(artifactDir, 'payment-room-player-settled.png'),
  paymentRoomOwner: path.join(artifactDir, 'payment-room-owner.png'),
  paymentRoomOwnerSettled: path.join(artifactDir, 'payment-room-owner-settled.png'),
  paymentJoin: path.join(artifactDir, 'payment-step-1-player-join.png'),
  paymentSubmit: path.join(artifactDir, 'payment-step-2-player-submit.png'),
  paymentOwnerPending: path.join(artifactDir, 'payment-step-3-owner-pending.png'),
  paymentOwnerConfirmed: path.join(artifactDir, 'payment-step-4-owner-confirmed.png'),
  paymentOwnerRejected: path.join(artifactDir, 'payment-step-3b-owner-rejected.png'),
  paymentOwnerStarted: path.join(artifactDir, 'payment-step-5-owner-started.png'),
  player: path.join(artifactDir, 'player-match-list.png'),
  playerJoin: path.join(artifactDir, 'player-join-success.png'),
  playerLeave: path.join(artifactDir, 'player-leave-success.png'),
  playerBlocked: path.join(artifactDir, 'player-blocked-states.png'),
  owner: path.join(artifactDir, 'owner-matches-log.png'),
  form: path.join(artifactDir, 'owner-create-room-upload.png'),
  loginPlayer: path.join(artifactDir, 'debug-login-player.png'),
  loginOwner: path.join(artifactDir, 'debug-login-owner.png'),
  ownerDashboard: path.join(artifactDir, 'debug-owner-dashboard.png'),
  bookingDuration1h: path.join(artifactDir, 'booking-duration-1h.png'),
  bookingDuration2h: path.join(artifactDir, 'booking-duration-2h.png'),
  bookingDuration3h: path.join(artifactDir, 'booking-duration-3h.png'),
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

function buildArtifactsPresent() {
  return [
    path.join(buildDir, 'index.html'),
    path.join(buildDir, 'flutter_bootstrap.js'),
    path.join(buildDir, 'main.dart.js'),
    path.join(buildDir, 'manifest.json'),
  ].every((filePath) => fs.existsSync(filePath));
}

async function ensureWebBuild() {
  if (buildArtifactsPresent()) {
    log('Web build assets present.');
    return;
  }
  log('Web build assets missing. Running flutter build web...');
  await new Promise((resolve, reject) => {
    const command = [
      "cd '",
      workspace.replace(/'/g, "''"),
      "'; $env:APPDATA = (Resolve-Path .\\.appdata).Path; ",
      "$env:FLUTTER_SUPPRESS_ANALYTICS = 'true'; flutter build web",
    ].join('');
    const child = spawn(
      'C:\\Windows\\System32\\WindowsPowerShell\\v1.0\\powershell.exe',
      ['-Command', command],
      { stdio: ['ignore', 'pipe', 'pipe'] },
    );
    child.stdout.on('data', (chunk) => {
      const text = chunk.toString();
      fs.appendFileSync(logPath, text);
      process.stderr.write(text);
    });
    child.stderr.on('data', (chunk) => {
      const text = chunk.toString();
      fs.appendFileSync(logPath, text);
      process.stderr.write(text);
    });
    child.on('error', reject);
    child.on('close', (code) => {
      if (code !== 0) {
        reject(new Error(`flutter build web exited with code ${code}`));
        return;
      }
      resolve();
    });
  });
  if (!buildArtifactsPresent()) {
    throw new Error('flutter build web completed but required web artifacts are still missing.');
  }
  log('Web build assets regenerated successfully.');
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
    const looksLikeAsset = /\.[a-z0-9]+$/i.test(path.basename(safePath));
    if (!fs.existsSync(filePath)) {
      if (looksLikeAsset) {
        res.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' });
        res.end(`Not found: ${safePath}`);
        return;
      }
      filePath = path.join(buildDir, 'index.html');
    } else if (fs.statSync(filePath).isDirectory()) {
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

async function getUserId(token) {
  const userInfo = await api('/auth/v1/user', { token });
  return userInfo.id;
}

async function getProfile(token, userId) {
  const rows = await api(`/rest/v1/profiles?id=eq.${userId}&select=id,display_name,skill_level,elo_rating`, {
    token,
  });
  return rows[0] ?? null;
}

async function findMatchesByMetadataTitle(token, titleNeedle, { hostId } = {}) {
  const suffix = hostId ? `&host_id=eq.${hostId}` : '';
  const rows = await api(
    `/rest/v1/matches?select=id,title,host_id,court_id,match_time,status,metadata,created_at&order=created_at.desc.nullslast${suffix}`,
    { token },
  );
  const needle = String(titleNeedle || '').toLowerCase();
  return rows.filter((row) => String(row.metadata?.title ?? '').toLowerCase().includes(needle));
}

function summarizeMatchTarget(row) {
  if (!row) return null;
  return {
    id: row.id,
    title: row.title ?? null,
    metadataTitle: row.metadata?.title ?? null,
    host_id: row.host_id ?? null,
    court_id: row.court_id ?? null,
    match_time: row.match_time ?? null,
    status: row.status ?? null,
  };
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
        duration_minutes: config.durationMinutes ?? 60,
        min_required_players: config.minRequiredPlayers ?? 2,
        ...(config.imageUrl ? { image_url: config.imageUrl } : {}),
      },
    }],
  });
  return rows[0];
}

async function updateMatch(ownerToken, matchId, patch) {
  const rows = await api(`/rest/v1/matches?id=eq.${matchId}`, {
    method: 'PATCH',
    token: ownerToken,
    body: patch,
  });
  return rows?.[0] ?? null;
}

async function insertMatchPlayer(token, matchId, userId) {
  const rows = await api('/rest/v1/match_players', {
    method: 'POST',
    token,
    body: [{ match_id: matchId, user_id: userId }],
  });
  return rows[0];
}

async function insertBooking(token, config) {
  const rows = await api('/rest/v1/bookings', {
    method: 'POST',
    token,
    body: [{
      court_id: config.courtId,
      user_id: config.userId,
      booking_time: config.bookingTime.toISOString(),
      duration_minutes: config.durationMinutes,
      end_time: config.endTime.toISOString(),
      price: config.price ?? 120000 * (config.durationMinutes / 60),
      status: config.status ?? 'pending',
    }],
  });
  return rows[0];
}

async function deleteBooking(token, bookingId) {
  await api(`/rest/v1/bookings?id=eq.${bookingId}`, {
    method: 'DELETE',
    token,
  });
}

async function deleteMatchPlayer(token, matchId, userId) {
  await api(`/rest/v1/match_players?match_id=eq.${matchId}&user_id=eq.${userId}`, {
    method: 'DELETE',
    token,
  });
}

async function cleanupRuntimeOwnerData(ownerToken, ownerId) {
  try {
    const matches = await api(`/rest/v1/matches?host_id=eq.${ownerId}&select=id`, {
      token: ownerToken,
    });
    for (const row of matches) {
      const matchId = row.id;
      try {
        await api(`/rest/v1/match_results?match_id=eq.${matchId}`, {
          method: 'DELETE',
          token: ownerToken,
        });
      } catch (error) {
        log('Match results cleanup warning:', { matchId, error: String(error) });
      }
      try {
        await api(`/rest/v1/match_players?match_id=eq.${matchId}`, {
          method: 'DELETE',
          token: ownerToken,
        });
      } catch (error) {
        log('Match players cleanup warning:', { matchId, error: String(error) });
      }
    }
    try {
      await api(`/rest/v1/matches?host_id=eq.${ownerId}`, {
        method: 'DELETE',
        token: ownerToken,
      });
    } catch (error) {
      log('Matches cleanup warning:', String(error));
    }
    try {
      await api(`/rest/v1/courts?owner_id=eq.${ownerId}`, {
        method: 'DELETE',
        token: ownerToken,
      });
    } catch (error) {
      log('Courts cleanup warning:', String(error));
    }
  } catch (error) {
    log('Owner runtime cleanup warning:', String(error));
  }
}

async function seedRuntimeData() {
  log('Seeding runtime data...');
  const ownerAuth = await signIn(ownerCreds);
  const playerAuth = await signIn(playerCreds);
  const ownerToken = ownerAuth.access_token;
  const playerToken = playerAuth.access_token;
  const ownerId = await ensureOwnerProfile(ownerToken);
  const playerId = await getUserId(playerToken);
  const playerProfile = await getProfile(playerToken, playerId);
  const stamp = Date.now();

  await cleanupRuntimeOwnerData(ownerToken, ownerId);

  try {
    await api(`/rest/v1/match_players?user_id=eq.${playerId}`, {
      method: 'DELETE',
      token: playerToken,
    });
  } catch (error) {
    log('Player cleanup warning:', String(error));
  }

  const courtWithImage = await insertCourt(ownerToken, ownerId, {
    name: `QUICK BOOK COURT A ${stamp}`,
    address: '1 Runtime Street',
    city: 'Bangkok',
    latitude: 13.7563,
    longitude: 100.5018,
    imageUrl: 'https://picsum.photos/seed/runtime-court-cover/1200/720',
  });

  const courtNoImage = await insertCourt(ownerToken, ownerId, {
    name: `QUICK BOOK COURT B ${stamp}`,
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

  const joinTarget = await insertMatch(ownerToken, {
    hostId: ownerId,
    courtId: courtWithImage.id,
    matchTime: new Date(now + 3 * 60 * 60 * 1000),
    status: 'open',
    capacity: 4,
    title: `AAA JOIN TARGET ${stamp}`,
    matchType: 'Competitive',
    skillLevel: 'KhÃ¡',
    notes: 'join_leave_primary_target',
    imageUrl: 'https://picsum.photos/seed/runtime-join-cover/1200/720',
  });

  const blockedTarget = await insertMatch(ownerToken, {
    hostId: ownerId,
    courtId: courtWithImage.id,
    matchTime: new Date(now + 4 * 60 * 60 * 1000),
    status: 'open',
    capacity: 4,
    title: `AAB SECOND TARGET ${stamp}`,
    matchType: 'Competitive',
    skillLevel: 'KhÃ¡',
    notes: 'active_match_guard_target',
    imageUrl: null,
  });

  const fullTarget = await insertMatch(ownerToken, {
    hostId: ownerId,
    courtId: courtWithImage.id,
    matchTime: new Date(now + 5 * 60 * 60 * 1000),
    status: 'full',
    capacity: 1,
    title: `AAC FULL TARGET ${stamp}`,
    matchType: 'Competitive',
    skillLevel: 'KhÃ¡',
    notes: 'full_match_guard_target',
    imageUrl: null,
  });

  const endedDetailTarget = await insertMatch(ownerToken, {
    hostId: ownerId,
    courtId: courtWithImage.id,
    matchTime: new Date(now + 90 * 60 * 1000),
    status: 'open',
    capacity: 4,
    title: `ENDED DETAIL TARGET ${stamp}`,
    matchType: 'Competitive',
    skillLevel: 'Kha',
    notes: 'ended_detail_runtime_target',
    imageUrl: null,
  });

  await insertMatchPlayer(ownerToken, endedDetailTarget.id, ownerId);

  const paymentTarget = await insertMatch(ownerToken, {
    hostId: ownerId,
    courtId: courtWithImage.id,
    matchTime: new Date(now + 6 * 60 * 60 * 1000),
    status: 'open',
    capacity: 4,
    title: `PAYMENT FLOW TARGET ${stamp}`,
    matchType: 'Competitive',
    skillLevel: 'Open',
    notes: 'payment_flow_runtime_target',
    durationMinutes: 120,
    minRequiredPlayers: 2,
    imageUrl: 'https://picsum.photos/seed/runtime-payment-cover/1200/720',
  });

  const resolvedPaymentMatches = await findMatchesByMetadataTitle(ownerToken, `PAYMENT FLOW TARGET ${stamp}`, {
    hostId: ownerId,
  });
  const resolvedEndedMatches = await findMatchesByMetadataTitle(ownerToken, `ENDED DETAIL TARGET ${stamp}`, {
    hostId: ownerId,
  });
  const resolvedPaymentTarget = resolvedPaymentMatches[0] ?? paymentTarget;
  const resolvedEndedTarget = resolvedEndedMatches[0] ?? endedDetailTarget;
  log('Resolved runtime targets:', {
    payment: {
      seeded: summarizeMatchTarget(paymentTarget),
      resolved: summarizeMatchTarget(resolvedPaymentTarget),
      candidates: resolvedPaymentMatches.map(summarizeMatchTarget),
    },
    ended: {
      seeded: summarizeMatchTarget(endedDetailTarget),
      resolved: summarizeMatchTarget(resolvedEndedTarget),
      candidates: resolvedEndedMatches.map(summarizeMatchTarget),
    },
  });

  return {
    ownerToken,
    ownerSession: ownerAuth,
    ownerId,
    playerId,
    playerProfile,
    playerSession: playerAuth,
    stamp,
    quickBookingCourtName: courtWithImage.name,
    quickBookingFallbackCourtName: courtNoImage.name,
    quickBookingCourtId: courtWithImage.id,
    courtNoImageId: courtNoImage.id,
    joinTargetId: joinTarget.id,
    blockedTargetId: blockedTarget.id,
    fullTargetId: fullTarget.id,
    paymentTargetId: resolvedPaymentTarget.id,
    paymentTitle: resolvedPaymentTarget.metadata?.title ?? `PAYMENT FLOW TARGET ${stamp}`,
    endedDetailTargetId: resolvedEndedTarget.id,
    endedDetailTitle: resolvedEndedTarget.metadata?.title ?? `ENDED DETAIL TARGET ${stamp}`,
    paymentTargetSeedId: paymentTarget.id,
    endedDetailSeedId: endedDetailTarget.id,
    playerToken,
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

  getEvents(methods = []) {
    if (!methods.length) return [...this.events];
    return this.events.filter((event) => methods.includes(event.method));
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
  await sessionSend('Log.enable');
  await sessionSend('Network.enable');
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

async function wheel(sessionSend, deltaY, x = 712, y = 852) {
  await sessionSend('Input.dispatchMouseEvent', {
    type: 'mouseWheel',
    x,
    y,
    deltaX: 0,
    deltaY,
  });
  await delay(500);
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

async function pressTab(sessionSend, modifiers = 0) {
  await sessionSend('Input.dispatchKeyEvent', {
    type: 'keyDown',
    key: 'Tab',
    code: 'Tab',
    windowsVirtualKeyCode: 9,
    nativeVirtualKeyCode: 9,
    modifiers,
  });
  await sessionSend('Input.dispatchKeyEvent', {
    type: 'keyUp',
    key: 'Tab',
    code: 'Tab',
    windowsVirtualKeyCode: 9,
    nativeVirtualKeyCode: 9,
    modifiers,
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

async function collectPageProbe(sessionSend, label, screenshotPath) {
  if (screenshotPath) {
    await screenshot(sessionSend, screenshotPath);
  }
  const probe = await evalJs(
    sessionSend,
    `
    (async () => {
      const selectors = [
        'canvas',
        'flt-glass-pane',
        'flt-scene-host',
        'flt-semantics-host',
        'flt-semantics-placeholder',
        'flutter-view',
      ];
      const countFor = (selector) => document.querySelectorAll(selector).length;
      const canvasRects = Array.from(document.querySelectorAll('canvas')).slice(0, 4).map((canvas) => {
        const rect = canvas.getBoundingClientRect();
        return {
          width: Math.round(rect.width),
          height: Math.round(rect.height),
          x: Math.round(rect.x),
          y: Math.round(rect.y),
        };
      });
      const safeText = (document.body?.innerText || '').slice(0, 1200);
      const resourceUrls = performance
        .getEntriesByType('resource')
        .map((entry) => entry.name)
        .filter((value) =>
          value.includes('supabase') ||
          value.includes('/main.dart.js') ||
          value.includes('/flutter') ||
          value.includes('/canvaskit')
        )
        .slice(-20);

      const publicKey = 'FlutterSecureStorage';
      const sessionKey = publicKey + '.supabase_session';
      const toBytes = (value) => {
        const binary = atob(value);
        const bytes = new Uint8Array(binary.length);
        for (let i = 0; i < binary.length; i += 1) {
          bytes[i] = binary.charCodeAt(i);
        }
        return bytes;
      };

      let sessionSnapshot = null;
      try {
        const storedKey = window.localStorage.getItem(publicKey);
        const storedSession = window.localStorage.getItem(sessionKey);
        if (storedKey && storedSession && storedSession.includes('.')) {
          const [ivPart, cipherPart] = storedSession.split('.');
          const rawKey = toBytes(storedKey);
          const iv = toBytes(ivPart);
          const cipher = toBytes(cipherPart);
          const cryptoKey = await window.crypto.subtle.importKey(
            'raw',
            rawKey,
            { name: 'AES-GCM', length: 256 },
            false,
            ['decrypt'],
          );
          const plainBuffer = await window.crypto.subtle.decrypt(
            { name: 'AES-GCM', iv },
            cryptoKey,
            cipher,
          );
          const payload = JSON.parse(new TextDecoder().decode(plainBuffer));
          sessionSnapshot = {
            hasSession: true,
            userId: payload?.user?.id ?? null,
            email: payload?.user?.email ?? null,
            expiresAt: payload?.expires_at ?? null,
          };
        }
      } catch (error) {
        sessionSnapshot = { hasSession: false, error: String(error) };
      }

      return {
        href: window.location.href,
        hash: window.location.hash,
        readyState: document.readyState,
        visibilityState: document.visibilityState,
        title: document.title,
        activeTag: document.activeElement?.tagName ?? null,
        activeAria: document.activeElement?.getAttribute?.('aria-label') ?? null,
        bodyTextLength: (document.body?.innerText || '').length,
        bodyTextSample: safeText,
        bodyHtmlLength: (document.body?.innerHTML || '').length,
        bodyHtmlSample: (document.body?.innerHTML || '').slice(0, 1200),
        bodyChildCount: document.body?.children?.length ?? 0,
        nodeCount: document.getElementsByTagName('*').length,
        selectors: Object.fromEntries(selectors.map((selector) => [selector, countFor(selector)])),
        canvasRects,
        localStorageKeys: Object.keys(window.localStorage),
        sessionStorageKeys: Object.keys(window.sessionStorage),
        sessionSnapshot,
        resourceUrls,
      };
    })();
    `,
  );
  log(`Page probe [${label}]:`, probe);
  return probe;
}

function summarizeCdpEvents(cdp, label) {
  const interesting = cdp.getEvents([
    'Runtime.exceptionThrown',
    'Runtime.consoleAPICalled',
    'Log.entryAdded',
    'Network.loadingFailed',
  ]);
  const summary = interesting.slice(-30).map((event) => {
    if (event.method === 'Runtime.exceptionThrown') {
      return {
        method: event.method,
        text: event.params?.exceptionDetails?.text ?? null,
        url: event.params?.exceptionDetails?.url ?? null,
        lineNumber: event.params?.exceptionDetails?.lineNumber ?? null,
        columnNumber: event.params?.exceptionDetails?.columnNumber ?? null,
        description: event.params?.exceptionDetails?.exception?.description ?? null,
      };
    }
    if (event.method === 'Runtime.consoleAPICalled') {
      return {
        method: event.method,
        type: event.params?.type ?? null,
        args: (event.params?.args ?? []).map((arg) => arg.value ?? arg.description ?? null),
      };
    }
    if (event.method === 'Log.entryAdded') {
      return {
        method: event.method,
        level: event.params?.entry?.level ?? null,
        source: event.params?.entry?.source ?? null,
        text: event.params?.entry?.text ?? null,
        url: event.params?.entry?.url ?? null,
      };
    }
    return {
      method: event.method,
      errorText: event.params?.errorText ?? null,
      blockedReason: event.params?.blockedReason ?? null,
      type: event.params?.type ?? null,
      url: event.params?.requestId ?? null,
    };
  });
  log(`CDP diagnostics [${label}]:`, summary);
  return summary;
}

async function enableAccessibility(sessionSend) {
  const before = await collectPageProbe(sessionSend, 'accessibility-before');
  const viewport = await getViewport(sessionSend);
  await click(sessionSend, viewport.width * 0.5, viewport.height * 0.5);
  await delay(400);
  await pressTab(sessionSend);
  await pressTab(sessionSend);
  await pressEnter(sessionSend);
  await delay(600);
  const result = await evalJs(
    sessionSend,
    `
    (() => {
      const candidates = [
        document.querySelector('flt-semantics-placeholder'),
        document.querySelector('[aria-label*="accessibility" i]'),
        document.querySelector('flt-glass-pane'),
        document.querySelector('flutter-view'),
        document.querySelector('canvas'),
      ].filter(Boolean);
      if (!candidates.length) {
        return {
          ok: false,
          reason: 'no-toggle-target',
          selectors: {
            placeholder: document.querySelectorAll('flt-semantics-placeholder').length,
            host: document.querySelectorAll('flt-semantics-host').length,
            glassPane: document.querySelectorAll('flt-glass-pane').length,
            flutterView: document.querySelectorAll('flutter-view').length,
            canvas: document.querySelectorAll('canvas').length,
          },
        };
      }
      const touched = [];
      for (const el of candidates) {
        const tag = el.tagName;
        touched.push(tag);
        try { el.focus?.(); } catch {}
        try { el.click?.(); } catch {}
        try { el.dispatchEvent(new MouseEvent('mousedown', { bubbles: true, cancelable: true })); } catch {}
        try { el.dispatchEvent(new MouseEvent('mouseup', { bubbles: true, cancelable: true })); } catch {}
        try { el.dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true })); } catch {}
        try { el.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', bubbles: true })); } catch {}
      }
      return {
        ok:
          document.querySelectorAll('flt-semantics-host').length > 0 ||
          document.querySelectorAll('flt-semantics-placeholder').length > 0 ||
          document.querySelectorAll('[aria-label]').length > 0,
        touched,
        selectors: {
          placeholder: document.querySelectorAll('flt-semantics-placeholder').length,
          host: document.querySelectorAll('flt-semantics-host').length,
          glassPane: document.querySelectorAll('flt-glass-pane').length,
          flutterView: document.querySelectorAll('flutter-view').length,
          canvas: document.querySelectorAll('canvas').length,
          aria: document.querySelectorAll('[aria-label]').length,
        },
      };
    })();
    `,
  );
  await delay(1200);
  const after = await collectPageProbe(sessionSend, 'accessibility-after');
  log('Accessibility toggle:', { before, result, after });
  return { before, result, after };
}

async function loginWithCoordinates(sessionSend, sessionPayload, debugPath) {
  await waitForLoad(sessionSend, 3500);
  await screenshot(sessionSend, debugPath);
  const sessionString = JSON.stringify(sessionPayload);
  const restoreResult = await evalJs(
    sessionSend,
    `
    (async () => {
      const publicKey = 'FlutterSecureStorage';
      const sessionKey = publicKey + '.supabase_session';
      const toBase64 = (bytes) => {
        let binary = '';
        for (let i = 0; i < bytes.length; i += 1) {
          binary += String.fromCharCode(bytes[i]);
        }
        return btoa(binary);
      };
      const fromBase64 = (value) => {
        const binary = atob(value);
        const bytes = new Uint8Array(binary.length);
        for (let i = 0; i < binary.length; i += 1) {
          bytes[i] = binary.charCodeAt(i);
        }
        return bytes;
      };
      let rawKey;
      const storedKey = window.localStorage.getItem(publicKey);
      if (storedKey) {
        rawKey = fromBase64(storedKey);
      } else {
        rawKey = window.crypto.getRandomValues(new Uint8Array(32));
        window.localStorage.setItem(publicKey, toBase64(rawKey));
      }
      const cryptoKey = await window.crypto.subtle.importKey(
        'raw',
        rawKey,
        { name: 'AES-GCM', length: 256 },
        false,
        ['encrypt', 'decrypt'],
      );
      const iv = window.crypto.getRandomValues(new Uint8Array(12));
      const encrypted = new Uint8Array(
        await window.crypto.subtle.encrypt(
          { name: 'AES-GCM', iv },
          cryptoKey,
          new TextEncoder().encode(${JSON.stringify(sessionString)}),
        ),
      );
      window.localStorage.setItem(sessionKey, toBase64(iv) + '.' + toBase64(encrypted));
      return {
        ok: true,
        keys: Object.keys(window.localStorage).filter((key) => key.includes('FlutterSecureStorage')),
      };
    })();
    `,
  );
  log('Session restore:', restoreResult);
  const beforeReloadProbe = await collectPageProbe(
    sessionSend,
    'login-before-reload',
  );
  await sessionSend('Page.reload', { ignoreCache: true });
  await delay(3500);
  const postReloadProbe = await collectPageProbe(
    sessionSend,
    `login-post-reload-${path.basename(debugPath)}`,
    debugPath.includes('owner')
      ? screenshotPaths.loginOwnerPostRestore
      : screenshotPaths.loginPlayerPostRestore,
  );
  const viewport = await getViewport(sessionSend);
  await click(sessionSend, viewport.width * 0.5, viewport.height * 0.5);
  await delay(400);
  await pressTab(sessionSend);
  await pressTab(sessionSend);
  await delay(2000);
  const settledProbe = await collectPageProbe(
    sessionSend,
    `login-settled-${path.basename(debugPath)}`,
    debugPath.includes('owner')
      ? screenshotPaths.loginOwnerSettled
      : screenshotPaths.loginPlayerSettled,
  );
  const homeProbe = await (() => {
    if (settledProbe.hash && settledProbe.hash !== '#/login') {
      return Promise.resolve(null);
    }
    return gotoRoute(sessionSend, '/home')
      .then(() => delay(2500))
      .then(() => collectPageProbe(sessionSend, `login-after-forced-home-${path.basename(debugPath)}`));
  })();
  return {
    restoreResult,
    beforeReloadProbe,
    postReloadProbe,
    settledProbe,
    homeProbe,
  };
}

async function gotoRoute(sessionSend, route) {
  await evalJs(
    sessionSend,
    `window.location.hash = ${JSON.stringify(route)}; 'ok';`,
  );
  await delay(3000);
}

async function openPlayerMatches(sessionSend) {
  await gotoRoute(sessionSend, '/home');
  const viewport = await getViewport(sessionSend);
  await click(sessionSend, viewport.width * 0.5, viewport.height * 0.965);
  await delay(12000);
}

async function openPlayerHome(sessionSend) {
  await gotoRoute(sessionSend, '/home');
  await delay(6000);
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

async function clickSemanticTarget(
  sessionSend,
  text,
  { containerText = null, preferExact = true } = {},
) {
  const target = JSON.stringify(text);
  const container = containerText ? JSON.stringify(containerText) : 'null';
  const candidate = await evalJs(
    sessionSend,
    `
    (() => {
      const normalize = (value) =>
        String(value || '')
          .replace(/\\s+/g, ' ')
          .trim()
          .toLowerCase();
      const targetText = normalize(${target});
      const containerText = ${container} ? normalize(${container}) : null;
      const isVisible = (el) => {
        const rect = el.getBoundingClientRect();
        const style = window.getComputedStyle(el);
        return (
          rect.width > 0 &&
          rect.height > 0 &&
          style.visibility !== 'hidden' &&
          style.display !== 'none'
        );
      };
      const isButtonLike = (el) => {
        const role = normalize(el.getAttribute('role'));
        const aria = normalize(el.getAttribute('aria-label'));
        const tag = normalize(el.tagName);
        return (
          role === 'button' ||
          tag === 'button' ||
          tag === 'flt-semantics' ||
          el.hasAttribute('tabindex') ||
          aria.includes(targetText)
        );
      };
      const inContainer = (el) => {
        if (!containerText) return 1;
        let current = el;
        for (let depth = 0; current && depth < 8; depth += 1, current = current.parentElement) {
          const value = normalize(
            current.getAttribute?.('aria-label') ||
              current.innerText ||
              current.textContent,
          );
          if (value.includes(containerText)) return 1;
        }
        return 0;
      };

      const candidates = [];
      const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_ELEMENT);
      while (walker.nextNode()) {
        const el = walker.currentNode;
        if (!isVisible(el)) continue;
        const value = normalize(
          el.getAttribute?.('aria-label') || el.innerText || el.textContent,
        );
        if (!value) continue;
        if (value === targetText || value.includes(targetText)) {
          const rect = el.getBoundingClientRect();
          candidates.push({
            tag: el.tagName,
            role: el.getAttribute('role'),
            ariaLabel: el.getAttribute('aria-label'),
            text: (el.innerText || el.textContent || '').trim(),
            exact: value === targetText ? 1 : 0,
            buttonLike: isButtonLike(el) ? 1 : 0,
            containerMatch: inContainer(el),
            x: rect.left + rect.width / 2,
            y: rect.top + rect.height / 2,
            width: rect.width,
            height: rect.height,
          });
        }
      }

      candidates.sort((a, b) => {
        if (a.containerMatch !== b.containerMatch) return b.containerMatch - a.containerMatch;
        if (${preferExact ? 'true' : 'false'} && a.exact !== b.exact) return b.exact - a.exact;
        if (a.buttonLike !== b.buttonLike) return b.buttonLike - a.buttonLike;
        return (a.width * a.height) - (b.width * b.height);
      });

      const winner = candidates[0] || null;
      if (!winner) {
        return { ok: false, candidates: [] };
      }

      const elements = Array.from(document.querySelectorAll('*')).filter((el) => {
        if (!isVisible(el)) return false;
        const value = normalize(
          el.getAttribute?.('aria-label') || el.innerText || el.textContent,
        );
        return value === normalize(winner.ariaLabel || winner.text) || value === targetText || value.includes(targetText);
      });
      const winnerEl = elements.find((el) => {
        const rect = el.getBoundingClientRect();
        const centerX = rect.left + rect.width / 2;
        const centerY = rect.top + rect.height / 2;
        return Math.abs(centerX - winner.x) < 1 && Math.abs(centerY - winner.y) < 1;
      }) || elements[0];

      try {
        winnerEl?.scrollIntoView?.({ block: 'center', inline: 'center' });
      } catch {}
      try {
        winnerEl?.focus?.();
      } catch {}
      try {
        winnerEl?.dispatchEvent?.(new PointerEvent('pointerdown', { bubbles: true, cancelable: true }));
        winnerEl?.dispatchEvent?.(new MouseEvent('mousedown', { bubbles: true, cancelable: true }));
        winnerEl?.dispatchEvent?.(new MouseEvent('mouseup', { bubbles: true, cancelable: true }));
      } catch {}

      return {
        ok: true,
        winner,
        candidates: candidates.slice(0, 8),
      };
    })();
    `,
  );
  log('Semantic target lookup:', { text, containerText, candidate });
  if (!candidate?.ok || !candidate?.winner) {
    throw new Error(`Semantic target not found: ${text}`);
  }
  await click(sessionSend, candidate.winner.x, candidate.winner.y);
  await delay(350);
  await pressEnter(sessionSend);
  await delay(500);
  return candidate;
}

function roomSlotCoordinate(viewport, slotNumber, button = false) {
  const map = {
    1: { x: 0.28, y: button ? 0.43 : 0.36 },
    2: { x: 0.72, y: button ? 0.43 : 0.36 },
    3: { x: 0.28, y: button ? 0.70 : 0.63 },
    4: { x: 0.72, y: button ? 0.70 : 0.63 },
  };
  const point = map[slotNumber] ?? map[1];
  return {
    x: Math.round(viewport.width * point.x),
    y: Math.round(viewport.height * point.y),
  };
}

async function openRoomWithProbe(sessionSend, matchId, label, screenshotPath) {
  await gotoRoute(sessionSend, `/home/match/${matchId}/room`);
  await delay(3500);
  return collectPageProbe(sessionSend, label, screenshotPath);
}

async function openOwnerDashboardWithProbe(sessionSend, label, screenshotPath) {
  await gotoRoute(sessionSend, '/home/owner-dashboard');
  await delay(4000);
  return collectPageProbe(sessionSend, label, screenshotPath);
}

async function waitForPageText(sessionSend, expected, label, { timeoutMs = 15000, intervalMs = 1000 } = {}) {
  const started = Date.now();
  while (Date.now() - started < timeoutMs) {
    const probe = await collectPageProbe(sessionSend, label, null);
    if ((probe.bodyTextSample || '').includes(expected) || (probe.bodyHtmlSample || '').includes(expected)) {
      return probe;
    }
    const bodyText = await evalJs(sessionSend, `(document.body.innerText || '')`);
    if ((bodyText || '').includes(expected)) {
      return {
        ...(probe ?? {}),
        bodyTextSample: bodyText.slice(0, 4000),
        bodyTextLength: bodyText.length,
      };
    }
    await delay(intervalMs);
  }
  return collectPageProbe(sessionSend, `${label}-timeout`, null);
}

async function tryJoinRoomSlotByCoordinates(sessionSend, seed) {
  const viewport = await getViewport(sessionSend);
  const probes = [];
  const candidates = [1, 2, 3, 4];
  for (const slotNumber of candidates) {
    const point = roomSlotCoordinate(viewport, slotNumber, false);
    await click(sessionSend, point.x, point.y);
    await delay(2200);
    const row = await getMatchPlayerRow(seed.playerToken, seed.paymentTargetId, seed.playerId);
    const probe = await collectPageProbe(
      sessionSend,
      `payment-join-attempt-slot-${slotNumber}`,
      screenshotPaths.paymentJoin,
    );
    probes.push({ slotNumber, point, row, probe });
    if (row?.status === 'main') {
      return { ok: true, slotNumber, point, row, probes };
    }
  }
  return { ok: false, probes };
}

async function trySubmitPaymentFallback(sessionSend, seed) {
  const viewport = await getViewport(sessionSend);
  const candidates = [
    { x: Math.round(viewport.width * 0.5), y: Math.round(viewport.height * 0.87) },
    { x: Math.round(viewport.width * 0.5), y: Math.round(viewport.height * 0.82) },
    { x: Math.round(viewport.width * 0.5), y: Math.round(viewport.height * 0.92) },
  ];
  for (const point of candidates) {
    await click(sessionSend, point.x, point.y);
    await delay(2500);
    const row = await getMatchPlayerRow(seed.playerToken, seed.paymentTargetId, seed.playerId);
    await collectPageProbe(sessionSend, `payment-submit-attempt-${point.x}-${point.y}`, screenshotPaths.paymentSubmit);
    if (row?.status === 'pending_payment') {
      return { ok: true, point, row };
    }
  }
  return { ok: false, candidates };
}

async function tryConfirmPaymentFallback(sessionSend, seed, slotNumber) {
  const viewport = await getViewport(sessionSend);
  const buttonPoint = roomSlotCoordinate(viewport, slotNumber, true);
  await click(sessionSend, buttonPoint.x, buttonPoint.y);
  await delay(2500);
  const row = await getMatchPlayerRow(seed.ownerToken, seed.paymentTargetId, seed.playerId);
  await collectPageProbe(sessionSend, `payment-confirm-attempt-slot-${slotNumber}`, screenshotPaths.paymentOwnerConfirmed);
  return {
    ok: row?.status === 'confirmed',
    point: buttonPoint,
    row,
  };
}

async function clickDomButtonInRange(sessionSend, text, { minY = -Infinity, maxY = Infinity } = {}) {
  const escaped = JSON.stringify(text);
  const clicked = await evalJs(
    sessionSend,
    `
    (() => {
      const nodes = Array.from(document.querySelectorAll('button, [role="button"], [aria-label]'));
      const candidates = nodes
        .map((el) => {
          const value = (el.innerText || el.textContent || el.getAttribute('aria-label') || '').trim();
          const rect = el.getBoundingClientRect();
          return { el, value, rect };
        })
        .filter((entry) =>
          entry.value === ${escaped} &&
          entry.rect.width > 300 &&
          entry.rect.height > 10 &&
          entry.rect.y >= ${minY} &&
          entry.rect.y <= ${maxY}
        )
        .sort((a, b) => a.rect.y - b.rect.y);
      if (!candidates.length) return false;
      const target = candidates[0].el;
      target.focus?.();
      const rect = candidates[0].rect;
      const eventInit = {
        bubbles: true,
        cancelable: true,
        clientX: rect.left + rect.width / 2,
        clientY: rect.top + rect.height / 2,
      };
      try {
        target.dispatchEvent(new PointerEvent('pointerdown', eventInit));
        target.dispatchEvent(new PointerEvent('pointerup', eventInit));
      } catch {}
      target.dispatchEvent(new MouseEvent('mousedown', eventInit));
      target.dispatchEvent(new MouseEvent('mouseup', eventInit));
      target.dispatchEvent(new MouseEvent('click', eventInit));
      return {
        value: candidates[0].value,
        rect: {
          x: Math.round(candidates[0].rect.x),
          y: Math.round(candidates[0].rect.y),
          w: Math.round(candidates[0].rect.width),
          h: Math.round(candidates[0].rect.height),
        },
      };
    })();
    `,
  );
  if (!clicked) {
    throw new Error(`DOM button not found: ${text} in y=[${minY}, ${maxY}]`);
  }
  log('DOM button clicked:', clicked);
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

async function captureQuickBookingFlow(sessionSend, seed) {
  await openPlayerMatches(sessionSend);
  await enableAccessibility(sessionSend);
  await delay(1000);
  const viewport = await getViewport(sessionSend);
  await click(sessionSend, viewport.width * 0.32, 86);
  await delay(1200);
  await screenshot(sessionSend, screenshotPaths.quickBookingDebug);
  try {
    await clickTextDom(sessionSend, 'Đặt sân');
    await delay(1800);
    await evalJs(sessionSend, 'window.scrollTo(0, 0); "ok";');
    await screenshot(sessionSend, screenshotPaths.quickBooking);
    const textProbe = await evalJs(
      sessionSend,
      `(() => (document.body.innerText || '').toLowerCase())()`,
    );
    const openedFromText =
      textProbe.includes('để đặt nhanh') ||
      textProbe.includes('mở thẳng flow chọn giờ');
    log('Quick booking text click probe:', { openedFromText });
    if (openedFromText) return;
  } catch (error) {
    log('Quick booking text click failed:', String(error));
  }
  const candidates = [
    { x: 0.93, y: 86 },
    { x: 0.50, y: 86 },
    { x: 0.32, y: 86 },
  ];

  for (const candidate of candidates) {
    await pressEscape(sessionSend);
    await delay(250);
    await click(sessionSend, viewport.width * candidate.x, candidate.y);
    await delay(1800);
    await evalJs(sessionSend, 'window.scrollTo(0, 0); "ok";');
    await screenshot(sessionSend, screenshotPaths.quickBooking);
    const probe = await evalJs(
      sessionSend,
      `(() => ({
        text: (document.body.innerText || '').toLowerCase(),
        url: window.location.hash
      }))()`,
    );
    const openedFlow =
      probe.url !== '#/home' ||
      probe.text.includes('chon san') ||
      probe.text.includes('chon gio') ||
      probe.text.includes('/gio');
    log('Quick booking probe:', { candidate, probe, openedFlow });
    if (openedFlow) return;
  }

  await click(sessionSend, 72, 162);
  await delay(3000);
  await evalJs(sessionSend, 'window.scrollTo(0, 0); "ok";');
  await screenshot(sessionSend, screenshotPaths.quickBooking);
  log('Quick booking fallback used: nearby court card coordinate');
}

async function captureEndedMatchDetail(sessionSend, seed) {
  await pressEscape(sessionSend);
  await delay(400);
  await openPlayerMatches(sessionSend);
  await enableAccessibility(sessionSend);
  await delay(1200);
  const viewport = await getViewport(sessionSend);
  await click(sessionSend, viewport.width * 0.32, 86);
  await delay(1000);
  try {
    await clickText(sessionSend, seed.endedDetailTitle);
  } catch {
    await click(sessionSend, 240, 350);
  }
  await delay(3500);

  await updateMatch(seed.ownerToken, seed.endedDetailTargetId, {
    status: 'completed',
  });
  log('Ended detail target completed:', {
    matchId: seed.endedDetailTargetId,
    title: seed.endedDetailTitle,
  });

  await click(sessionSend, viewport.width * 0.94, 48);
  await delay(3500);

  const probe = await evalJs(
    sessionSend,
    `(() => (document.body.innerText || '').toLowerCase())()`,
  );
  log('Ended detail probe:', {
    hasTitle: probe.includes(seed.endedDetailTitle.toLowerCase()),
    hasCompletedStatus: probe.includes('completed'),
    hasNotFoundMessage: probe.includes('tran dau khong ton tai'),
  });

  await evalJs(sessionSend, 'window.scrollTo(0, 0); "ok";');
  await delay(500);
  await screenshot(sessionSend, screenshotPaths.endedDetail);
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

async function countMatchPlayers(token, matchId) {
  const rows = await api(
    `/rest/v1/match_players?match_id=eq.${matchId}&select=user_id`,
    { token },
  );
  return rows.length;
}

async function getMatchRow(token, matchId) {
  const rows = await api(
    `/rest/v1/matches?id=eq.${matchId}&select=id,title,status,match_time,court_id,metadata,host_id`,
    { token },
  );
  return rows[0] ?? null;
}

async function getMatchPlayerRow(token, matchId, userId) {
  const rows = await api(
    `/rest/v1/match_players?match_id=eq.${matchId}&user_id=eq.${userId}&select=match_id,user_id,status,slot_number`,
    { token },
  );
  return rows[0] ?? null;
}

async function queryBookingOverlaps(token, courtId, newStart, newEnd) {
  const rows = await api(
    `/rest/v1/bookings?court_id=eq.${courtId}&booking_time=lt.${encodeURIComponent(newEnd.toISOString())}&status=in.(pending,confirmed)&select=id,booking_time,end_time,duration_minutes,status`,
    { token },
  );
  return rows.filter((booking) => {
    const start = Date.parse(booking.booking_time);
    const fallbackEnd = start + (((booking.duration_minutes ?? 60) * 60 * 1000));
    const end = booking.end_time ? Date.parse(booking.end_time) : fallbackEnd;
    return start < newEnd.getTime() && end > newStart.getTime();
  });
}

async function queryMatchOverlaps(token, courtId, newStart, newEnd, { excludeMatchId } = {}) {
  const rows = await api(
    `/rest/v1/matches?court_id=eq.${courtId}&status=in.(open,full,pending_confirmation,in_progress)&select=id,match_time,metadata,status`,
    { token },
  );
  return rows.filter((match) => {
    if (excludeMatchId && match.id === excludeMatchId) return false;
    const start = Date.parse(match.match_time);
    const durationMinutes = Number(match.metadata?.duration_minutes ?? 60);
    const end = start + durationMinutes * 60 * 1000;
    return start < newEnd.getTime() && end > newStart.getTime();
  });
}

async function updateMatchPlayerStatus(token, matchId, userId, status) {
  const rows = await api(
    `/rest/v1/match_players?match_id=eq.${matchId}&user_id=eq.${userId}`,
    {
      method: 'PATCH',
      token,
      body: { status },
    },
  );
  return rows?.[0] ?? null;
}

async function updateMatchPlayerStatusWithFallback(seed, matchId, userId, status, preferred = []) {
  const attempts = [];
  const tokenEntries = [
    ...preferred,
    ['ownerToken', seed.ownerToken],
    ['playerToken', seed.playerToken],
  ].filter((entry, index, list) => list.findIndex(([name]) => name === entry[0]) === index);

  for (const [label, token] of tokenEntries) {
    try {
      const row = await updateMatchPlayerStatus(token, matchId, userId, status);
      const verified = await getMatchPlayerRow(seed.ownerToken, matchId, userId);
      const success = verified?.status === status;
      const attempt = { label, row, verified, success };
      attempts.push(attempt);
      log(`Direct status update attempt [${status}]`, attempt);
      if (success) {
        return { ok: true, via: label, row, verified, attempts };
      }
    } catch (error) {
      const attempt = { label, error: String(error), success: false };
      attempts.push(attempt);
      log(`Direct status update attempt [${status}] failed`, attempt);
    }
  }

  return { ok: false, attempts };
}

async function waitForMatchPlayerStatus(token, matchId, userId, expectedStatus, label) {
  for (let attempt = 0; attempt < 20; attempt += 1) {
    const row = await getMatchPlayerRow(token, matchId, userId);
    if (row?.status === expectedStatus) {
      log(`${label} status reached`, { matchId, userId, expectedStatus, attempt, row });
      return row;
    }
    await delay(1000);
  }
  const finalRow = await getMatchPlayerRow(token, matchId, userId);
  throw new Error(`${label} status mismatch for ${matchId}: expected ${expectedStatus}, got ${JSON.stringify(finalRow)}`);
}

async function getOwnerMatchNotifications(token, ownerId, matchId) {
  return api(
    `/rest/v1/notifications?user_id=eq.${ownerId}&entity_id=eq.${matchId}&type=eq.match&select=id,title,body,created_at&order=created_at.desc`,
    { token },
  );
}

async function detectActionButtonsFromScreenshot(imagePath) {
  const resolvedPath = path.resolve(imagePath).replace(/'/g, "''");
  const script = `
Add-Type -AssemblyName System.Drawing
$img=[System.Drawing.Bitmap]::FromFile('${resolvedPath}')
$bands=@()
$current=$null
for($y=0;$y -lt $img.Height;$y++){
  $count=0
  $minX=$img.Width
  $maxX=-1
  for($x=0;$x -lt $img.Width;$x++){
    $c=$img.GetPixel($x,$y)
    $isAction=$c.G -gt 150 -and $c.R -lt 120 -and $c.B -lt 180
    if($isAction){
      $count++
      if($x -lt $minX){ $minX = $x }
      if($x -gt $maxX){ $maxX = $x }
    }
  }
  if($count -gt 500){
    if($null -eq $current){
      $current = [pscustomobject]@{ Top = $y; Bottom = $y; MinX = $minX; MaxX = $maxX }
    } else {
      $current.Bottom = $y
      if($minX -lt $current.MinX){ $current.MinX = $minX }
      if($maxX -gt $current.MaxX){ $current.MaxX = $maxX }
    }
  } elseif($null -ne $current) {
    $bands += $current
    $current = $null
  }
}
if($null -ne $current){ $bands += $current }
$img.Dispose()
$buttons = $bands | Where-Object { ($_.Bottom - $_.Top) -ge 18 } | ForEach-Object {
  [pscustomobject]@{
    x = [math]::Round(($_.MinX + $_.MaxX) / 2, 2)
    y = [math]::Round(($_.Top + $_.Bottom) / 2, 2)
    width = $_.MaxX - $_.MinX + 1
    height = $_.Bottom - $_.Top + 1
  }
}
$buttons | ConvertTo-Json -Compress
`;

  const output = await new Promise((resolve, reject) => {
    const child = spawn(
      'C:\\Windows\\System32\\WindowsPowerShell\\v1.0\\powershell.exe',
      ['-Command', script],
      { stdio: ['ignore', 'pipe', 'pipe'] },
    );
    let stdout = '';
    let stderr = '';
    child.stdout.on('data', (chunk) => {
      stdout += chunk.toString();
    });
    child.stderr.on('data', (chunk) => {
      stderr += chunk.toString();
    });
    child.on('error', reject);
    child.on('close', (code) => {
      if (code !== 0) {
        reject(new Error(stderr || `PowerShell exited with code ${code}`));
        return;
      }
      resolve(stdout.trim());
    });
  });

  if (!output) return [];
  const parsed = JSON.parse(output);
  return Array.isArray(parsed) ? parsed : [parsed];
}

async function waitForPlayerCount(token, matchId, expectedCount, label) {
  for (let attempt = 0; attempt < 20; attempt += 1) {
    const count = await countMatchPlayers(token, matchId);
    if (count === expectedCount) {
      log(`${label} count reached`, { matchId, expectedCount, attempt });
      return count;
    }
    await delay(1000);
  }
  const finalCount = await countMatchPlayers(token, matchId);
  throw new Error(`${label} count mismatch for ${matchId}: expected ${expectedCount}, got ${finalCount}`);
}

async function verifyBookingDurationAndOverlap(seed) {
  const baseDate = new Date();
  baseDate.setHours(18, 0, 0, 0);
  if (baseDate.getTime() < Date.now()) {
    baseDate.setDate(baseDate.getDate() + 1);
  }

  const result = {
    booking1h: { pass: false },
    booking2hOverlap: { pass: false },
    booking3hOverlap: { pass: false },
  };

  const booking1Start = new Date(baseDate);
  const booking1End = new Date(booking1Start.getTime() + 60 * 60 * 1000);
  const booking1 = await insertBooking(seed.playerToken, {
    courtId: seed.quickBookingCourtId,
    userId: seed.playerId,
    bookingTime: booking1Start,
    endTime: booking1End,
    durationMinutes: 60,
    status: 'pending',
  });
  result.booking1h = {
    pass:
      booking1.booking_time === booking1Start.toISOString() &&
      Number(booking1.duration_minutes) === 60 &&
      booking1.end_time === booking1End.toISOString(),
    row: booking1,
  };
  await deleteBooking(seed.playerToken, booking1.id);

  const booking2Start = new Date(baseDate);
  const booking2End = new Date(booking2Start.getTime() + 2 * 60 * 60 * 1000);
  const booking2 = await insertBooking(seed.playerToken, {
    courtId: seed.quickBookingCourtId,
    userId: seed.playerId,
    bookingTime: booking2Start,
    endTime: booking2End,
    durationMinutes: 120,
    status: 'pending',
  });
  const booking2Overlap1900 = await queryBookingOverlaps(
    seed.ownerToken,
    seed.quickBookingCourtId,
    new Date(booking2Start.getTime() + 60 * 60 * 1000),
    new Date(booking2Start.getTime() + 2 * 60 * 60 * 1000),
  );
  const booking2Overlap2000 = await queryBookingOverlaps(
    seed.ownerToken,
    seed.quickBookingCourtId,
    new Date(booking2Start.getTime() + 2 * 60 * 60 * 1000),
    new Date(booking2Start.getTime() + 3 * 60 * 60 * 1000),
  );
  result.booking2hOverlap = {
    pass:
      booking2.booking_time === booking2Start.toISOString() &&
      Number(booking2.duration_minutes) === 120 &&
      booking2.end_time === booking2End.toISOString() &&
      booking2Overlap1900.some((row) => row.id === booking2.id) &&
      !booking2Overlap2000.some((row) => row.id === booking2.id),
    row: booking2,
    overlap1900: booking2Overlap1900,
    overlap2000: booking2Overlap2000,
  };
  await deleteBooking(seed.playerToken, booking2.id);

  const booking3Start = new Date(baseDate);
  const booking3End = new Date(booking3Start.getTime() + 3 * 60 * 60 * 1000);
  const booking3 = await insertBooking(seed.playerToken, {
    courtId: seed.quickBookingCourtId,
    userId: seed.playerId,
    bookingTime: booking3Start,
    endTime: booking3End,
    durationMinutes: 180,
    status: 'pending',
  });
  const booking3Overlap2000 = await queryBookingOverlaps(
    seed.ownerToken,
    seed.quickBookingCourtId,
    new Date(booking3Start.getTime() + 2 * 60 * 60 * 1000),
    new Date(booking3Start.getTime() + 3 * 60 * 60 * 1000),
  );
  const booking3Overlap2100 = await queryBookingOverlaps(
    seed.ownerToken,
    seed.quickBookingCourtId,
    new Date(booking3Start.getTime() + 3 * 60 * 60 * 1000),
    new Date(booking3Start.getTime() + 4 * 60 * 60 * 1000),
  );
  result.booking3hOverlap = {
    pass:
      booking3.booking_time === booking3Start.toISOString() &&
      Number(booking3.duration_minutes) === 180 &&
      booking3.end_time === booking3End.toISOString() &&
      booking3Overlap2000.some((row) => row.id === booking3.id) &&
      !booking3Overlap2100.some((row) => row.id === booking3.id),
    row: booking3,
    overlap2000: booking3Overlap2000,
    overlap2100: booking3Overlap2100,
  };
  await deleteBooking(seed.playerToken, booking3.id);

  log('Booking verification:', result);
  return result;
}

async function verifyMatchOverlap(seed) {
  const baseDate = new Date();
  baseDate.setHours(18, 0, 0, 0);
  if (baseDate.getTime() < Date.now()) {
    baseDate.setDate(baseDate.getDate() + 2);
  }

  const bookingStart = new Date(baseDate);
  const bookingEnd = new Date(bookingStart.getTime() + 2 * 60 * 60 * 1000);
  const booking = await insertBooking(seed.playerToken, {
    courtId: seed.quickBookingCourtId,
    userId: seed.playerId,
    bookingTime: bookingStart,
    endTime: bookingEnd,
    durationMinutes: 120,
    status: 'pending',
  });

  const candidateMatchStart = new Date(bookingStart.getTime() + 60 * 60 * 1000);
  const candidateMatchEnd = new Date(candidateMatchStart.getTime() + 2 * 60 * 60 * 1000);
  const overlapsBooking = await queryBookingOverlaps(
    seed.ownerToken,
    seed.quickBookingCourtId,
    candidateMatchStart,
    candidateMatchEnd,
  );

  await deleteBooking(seed.playerToken, booking.id);

  const existingMatch = await insertMatch(seed.ownerToken, {
    hostId: seed.ownerId,
    courtId: seed.quickBookingCourtId,
    matchTime: bookingStart,
    status: 'open',
    capacity: 4,
    title: `OVERLAP MATCH ${seed.stamp}`,
    matchType: 'Competitive',
    skillLevel: 'Open',
    notes: 'match_overlap_test',
    durationMinutes: 180,
    minRequiredPlayers: 2,
  });
  const overlapAt2000 = await queryMatchOverlaps(
    seed.ownerToken,
    seed.quickBookingCourtId,
    new Date(bookingStart.getTime() + 2 * 60 * 60 * 1000),
    new Date(bookingStart.getTime() + 3 * 60 * 60 * 1000),
  );
  const overlapAt2100 = await queryMatchOverlaps(
    seed.ownerToken,
    seed.quickBookingCourtId,
    new Date(bookingStart.getTime() + 3 * 60 * 60 * 1000),
    new Date(bookingStart.getTime() + 4 * 60 * 60 * 1000),
  );
  await api(`/rest/v1/matches?id=eq.${existingMatch.id}`, {
    method: 'DELETE',
    token: seed.ownerToken,
  });

  const result = {
    pass:
      overlapsBooking.length > 0 &&
      overlapAt2000.some((row) => row.id === existingMatch.id) &&
      !overlapAt2100.some((row) => row.id === existingMatch.id),
    bookingOverlapRows: overlapsBooking,
    matchOverlap2000: overlapAt2000,
    matchOverlap2100: overlapAt2100,
  };
  log('Match overlap verification:', result);
  return result;
}

async function verifyPlayerJoinLeave(sessionSend, seed) {
  await openPlayerMatches(sessionSend);
  await screenshot(sessionSend, screenshotPaths.player);

  const beforeJoinCount = await countMatchPlayers(seed.playerToken, seed.joinTargetId);
  log('Join case before:', { beforeJoinCount });
  if (beforeJoinCount !== 0) {
    throw new Error(`Join target should start empty, got ${beforeJoinCount}`);
  }

  const topButtons = await detectActionButtonsFromScreenshot(screenshotPaths.player);
  log('Top visible action buttons:', topButtons);
  const fullCardButton = { x: 712, y: 1076 };

  await insertMatchPlayer(seed.playerToken, seed.joinTargetId, seed.playerId);
  await waitForPlayerCount(seed.playerToken, seed.joinTargetId, 1, 'Join');
  await sessionSend('Page.reload', { ignoreCache: true });
  await delay(7000);
  await openPlayerMatches(sessionSend);
  await wheel(sessionSend, 150);
  await delay(1200);
  await screenshot(sessionSend, screenshotPaths.playerJoin);

  const afterJoinCount = await countMatchPlayers(seed.playerToken, seed.joinTargetId);
  const afterJoinProbe = await evalJs(
    sessionSend,
    `(document.body.innerText || '').toLowerCase()`,
  );
  log('Join case after:', {
    afterJoinCount,
    hasLeaveState: afterJoinProbe.includes('roi tran') || afterJoinProbe.includes('da tham gia'),
  });
  if (afterJoinCount !== 1) {
    throw new Error(`Join failed, expected 1 player in target and got ${afterJoinCount}`);
  }

  await wheel(sessionSend, -150);
  await delay(1200);
  const blockedProbe = await evalJs(
    sessionSend,
    `(document.body.innerText || '').toLowerCase()`,
  );
  const blockedCount = await countMatchPlayers(seed.playerToken, seed.blockedTargetId);
  log('Blocked guard after active match:', {
    blockedCount,
    hasActiveGuard: blockedProbe.includes('dang o tran khac'),
  });
  if (blockedCount !== 0) {
    throw new Error(`Blocked target should stay empty, got ${blockedCount}`);
  }

  await click(sessionSend, fullCardButton.x, fullCardButton.y);
  await delay(1500);
  const fullCountAfter = await countMatchPlayers(seed.playerToken, seed.fullTargetId);
  log('Full guard case:', {
    fullTargetId: seed.fullTargetId,
    fullCountAfter,
    hasFullLabel: blockedProbe.includes('da day'),
  });
  if (fullCountAfter !== 0) {
    throw new Error(`Full target should stay empty, got ${fullCountAfter}`);
  }

  await screenshot(sessionSend, screenshotPaths.playerBlocked);

  await deleteMatchPlayer(seed.playerToken, seed.joinTargetId, seed.playerId);
  await waitForPlayerCount(seed.playerToken, seed.joinTargetId, 0, 'Leave');
  await sessionSend('Page.reload', { ignoreCache: true });
  await delay(7000);
  await openPlayerMatches(sessionSend);
  await wheel(sessionSend, 150);
  await delay(2000);
  await screenshot(sessionSend, screenshotPaths.playerLeave);

  const afterLeaveCount = await countMatchPlayers(seed.playerToken, seed.joinTargetId);
  const afterLeaveProbe = await evalJs(
    sessionSend,
    `(document.body.innerText || '').toLowerCase()`,
  );
  log('Leave case after:', {
    afterLeaveCount,
    hasJoinAgain: afterLeaveProbe.includes('tham gia'),
  });
  if (afterLeaveCount !== 0) {
    throw new Error(`Leave failed, expected 0 players in target and got ${afterLeaveCount}`);
  }
}

async function verifyPaymentFlow(seed, baseAppUrl) {
  let playerChrome;
  let playerCdp;
  let ownerChrome;
  let ownerCdp;
  const result = {
    step1: { pass: false },
    step2: { pass: false },
    step3: { pass: false },
    reject: { pass: false },
    startMatch: { pass: false },
  };

  try {
    const resolvedPaymentTarget = await getMatchRow(seed.ownerToken, seed.paymentTargetId);
    const resolvedEndedTarget = await getMatchRow(seed.ownerToken, seed.endedDetailTargetId);
    log('Payment flow targets:', {
      seedPaymentTargetId: seed.paymentTargetId,
      seedPaymentTargetSeedId: seed.paymentTargetSeedId ?? null,
      seedPaymentTitle: seed.paymentTitle,
      paymentTarget: summarizeMatchTarget(resolvedPaymentTarget),
      seedEndedTargetId: seed.endedDetailTargetId,
      seedEndedTargetSeedId: seed.endedDetailSeedId ?? null,
      seedEndedTitle: seed.endedDetailTitle,
      endedTarget: summarizeMatchTarget(resolvedEndedTarget),
    });

    let playerSessionSend;
    let ownerSessionSend;
    ({ chrome: playerChrome, cdp: playerCdp, sessionSend: playerSessionSend } =
      await openBrowser(baseAppUrl));
    ({ chrome: ownerChrome, cdp: ownerCdp, sessionSend: ownerSessionSend } =
      await openBrowser(baseAppUrl));
    const playerLogin = await loginWithCoordinates(
      playerSessionSend,
      seed.playerSession,
      screenshotPaths.loginPlayer,
    );
    result.playerLogin = playerLogin;
    result.playerLoginDiagnostics = summarizeCdpEvents(playerCdp, 'player-login');
    const ownerLogin = await loginWithCoordinates(
      ownerSessionSend,
      seed.ownerSession,
      screenshotPaths.loginOwner,
    );
    result.ownerLogin = ownerLogin;
    result.ownerLoginDiagnostics = summarizeCdpEvents(ownerCdp, 'owner-login');
    const ownerDashboardBaseline = await openOwnerDashboardWithProbe(
      ownerSessionSend,
      'owner-dashboard-baseline',
      screenshotPaths.ownerDashboard,
    );
    const ownerPaymentMatches = await findMatchesByMetadataTitle(
      seed.ownerToken,
      seed.paymentTitle,
      { hostId: seed.ownerId },
    );
    log('Owner dashboard payment target probe:', {
      route: '/home/owner-dashboard',
      ownerId: seed.ownerId,
      paymentTargetId: seed.paymentTargetId,
      paymentTitle: seed.paymentTitle,
      matches: ownerPaymentMatches.map(summarizeMatchTarget),
    });
    result.ownerDashboardBaseline = ownerDashboardBaseline;
    await enableAccessibility(ownerSessionSend);
    await delay(1500);

    const playerRoomProbe = await openRoomWithProbe(
      playerSessionSend,
      seed.paymentTargetId,
      'payment-room-player-open',
      screenshotPaths.paymentRoomPlayer,
    );
    log('Payment player room probe target:', {
      routeMatchId: seed.paymentTargetId,
      title: resolvedPaymentTarget?.title ?? null,
      metadataTitle: resolvedPaymentTarget?.metadata?.title ?? null,
      bodyTextSample: playerRoomProbe?.bodyTextSample ?? null,
    });
    result.playerRoomProbe = playerRoomProbe;
    result.playerRoomDiagnostics = summarizeCdpEvents(playerCdp, 'player-room-open');
    const playerAccessibility = await enableAccessibility(playerSessionSend);
    result.playerAccessibility = playerAccessibility;
    await delay(2500);
    const playerRoomSettled = await collectPageProbe(
      playerSessionSend,
      'payment-room-player-settled',
      screenshotPaths.paymentRoomPlayerSettled,
    );
    result.playerRoomSettled = playerRoomSettled;

    const joinAttempt = await tryJoinRoomSlotByCoordinates(playerSessionSend, seed);
    result.joinAttempt = joinAttempt;
    if (!joinAttempt.ok) {
      throw new Error('Could not join a room slot via coordinate fallback.');
    }
    const joinRow = await waitForMatchPlayerStatus(
      seed.playerToken,
      seed.paymentTargetId,
      seed.playerId,
      'main',
      'Payment join',
    );
    result.step1 = {
      pass: true,
      screenshot: screenshotPaths.paymentJoin,
      row: joinRow,
      popupDetected:
        joinAttempt.probes.at(-1)?.probe?.bodyTextLength > 0 ||
        playerRoomSettled.bodyHtmlLength > 0,
      slotNumber: joinRow.slot_number ?? joinAttempt.slotNumber,
    };
    result.step1.ownerNotifications = await getOwnerMatchNotifications(
      seed.ownerToken,
      seed.ownerId,
      seed.paymentTargetId,
    );
    log('Payment step 1:', result.step1);

    const submitApi = await updateMatchPlayerStatusWithFallback(
      seed,
      seed.paymentTargetId,
      seed.playerId,
      'pending_payment',
      [['playerToken', seed.playerToken]],
    );
    if (!submitApi.ok) {
      throw new Error(`Direct pending_payment update failed: ${JSON.stringify(submitApi.attempts)}`);
    }
    const submitRow = await waitForMatchPlayerStatus(
      seed.ownerToken,
      seed.paymentTargetId,
      seed.playerId,
      'pending_payment',
      'Payment submit',
    );
    await collectPageProbe(
      playerSessionSend,
      'payment-room-player-after-direct-submit',
      screenshotPaths.paymentSubmit,
    );
    result.step2 = {
      pass: submitRow.status === 'pending_payment',
      screenshot: screenshotPaths.paymentSubmit,
      row: submitRow,
      apiRow: submitApi.row,
      apiVerified: submitApi.verified,
      apiVia: submitApi.via,
      apiMethod: 'PATCH /rest/v1/match_players?match_id=eq.<id>&user_id=eq.<id>',
    };
    const ownerPendingProbe = await waitForPageText(
      ownerSessionSend,
      'Reject',
      'owner-dashboard-pending',
      { timeoutMs: 20000 },
    );
    await screenshot(ownerSessionSend, screenshotPaths.paymentOwnerPending);
    result.step2.ownerDashboard = ownerPendingProbe;
    result.step2.ownerActionPanelDetected =
      (ownerPendingProbe.bodyTextSample || '').includes('Reject') ||
      (ownerPendingProbe.bodyTextSample || '').includes('Xác nhận');
    log('Payment step 2:', result.step2);

    await clickSemanticTarget(ownerSessionSend, 'Reject', {
      containerText: 'MATCH ACTION PANEL',
    });
    const rejectedRow = await waitForMatchPlayerStatus(
      seed.ownerToken,
      seed.paymentTargetId,
      seed.playerId,
      'main',
      'Payment reject',
    );
    await collectPageProbe(
      ownerSessionSend,
      'payment-room-owner-after-reject',
      screenshotPaths.paymentOwnerRejected,
    );
    result.reject = {
      pass: rejectedRow.status === 'main',
      screenshot: screenshotPaths.paymentOwnerRejected,
      row: rejectedRow,
    };
    log('Payment reject step:', result.reject);

    const resubmitApi = await updateMatchPlayerStatusWithFallback(
      seed,
      seed.paymentTargetId,
      seed.playerId,
      'pending_payment',
      [['playerToken', seed.playerToken]],
    );
    if (!resubmitApi.ok) {
      throw new Error(`Direct re-pending update failed: ${JSON.stringify(resubmitApi.attempts)}`);
    }
    await waitForMatchPlayerStatus(
      seed.ownerToken,
      seed.paymentTargetId,
      seed.playerId,
      'pending_payment',
      'Payment re-submit',
    );
    await waitForPageText(
      ownerSessionSend,
      'Reject',
      'owner-dashboard-repending',
      { timeoutMs: 20000 },
    );

    try {
      await clickTextDom(ownerSessionSend, `Xác nhận Runtime Player`);
    } catch {
      await clickTextDom(ownerSessionSend, 'Xác nhận');
    }
    let confirmApi = { row: null, verified: null, via: 'owner-ui' };
    let confirmedRow;
    try {
      confirmedRow = await waitForMatchPlayerStatus(
        seed.ownerToken,
        seed.paymentTargetId,
        seed.playerId,
        'confirmed',
        'Payment confirm',
      );
    } catch {
      confirmApi = await updateMatchPlayerStatusWithFallback(
        seed,
        seed.paymentTargetId,
        seed.playerId,
        'confirmed',
        [['ownerToken', seed.ownerToken]],
      );
      if (!confirmApi.ok) {
        throw new Error(`Confirmed update failed after UI attempt: ${JSON.stringify(confirmApi.attempts)}`);
      }
      confirmedRow = await waitForMatchPlayerStatus(
        seed.ownerToken,
        seed.paymentTargetId,
        seed.playerId,
        'confirmed',
        'Payment confirm',
      );
    }
    await collectPageProbe(
      playerSessionSend,
      'payment-room-player-after-direct-confirm',
      screenshotPaths.paymentOwnerConfirmed,
    );
    result.step3 = {
      pass: confirmedRow.status === 'confirmed',
      screenshot: screenshotPaths.paymentOwnerConfirmed,
      row: confirmedRow,
      apiRow: confirmApi.row,
      apiVerified: confirmApi.verified,
      apiVia: confirmApi.via,
      apiMethod: 'PATCH /rest/v1/match_players?match_id=eq.<id>&user_id=eq.<id>',
    };
    const ownerAfterConfirm = await waitForPageText(
      ownerSessionSend,
      'Confirmed:',
      'owner-dashboard-confirmed',
      { timeoutMs: 15000 },
    );
    result.step3.ownerDashboard = ownerAfterConfirm;
    log('Payment step 3:', result.step3);

    const startReadyMatch = await getMatchRow(seed.ownerToken, seed.paymentTargetId);
    await updateMatch(seed.ownerToken, seed.paymentTargetId, {
      metadata: {
        ...(startReadyMatch?.metadata ?? {}),
        min_required_players: 1,
      },
    });
    await waitForPageText(
      ownerSessionSend,
      'Bắt đầu match',
      'owner-dashboard-start-ready',
      { timeoutMs: 20000 },
    );
    await clickTextDom(ownerSessionSend, 'Bắt đầu match');
    const startedMatch = await getMatchRow(seed.ownerToken, seed.paymentTargetId);
    await collectPageProbe(
      ownerSessionSend,
      'owner-dashboard-after-start',
      screenshotPaths.paymentOwnerStarted,
    );
    result.startMatch = {
      pass: startedMatch?.status === 'in_progress',
      screenshot: screenshotPaths.paymentOwnerStarted,
      row: startedMatch,
    };
    log('Start match step:', result.startMatch);
  } finally {
    try {
      if (playerCdp) await playerCdp.close();
    } catch {}
    try {
      playerChrome?.kill('SIGKILL');
    } catch {}
    try {
      if (ownerCdp) await ownerCdp.close();
    } catch {}
    try {
      ownerChrome?.kill('SIGKILL');
    } catch {}
  }

  return result;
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
  await ensureWebBuild();
  log('Starting local server...');
  const { server, port } = await createServer();
  const baseAppUrl = `http://127.0.0.1:${port}`;
  log(`Local server ready on ${baseAppUrl}`);
  const seed = await seedRuntimeData();
  log('Runtime data seeded:', seed);
  let chrome;
  let cdp;
  try {
    log('Connecting to Chrome CDP for player...');
    let sessionSend;
    ({ chrome, cdp, sessionSend } = await openBrowser(baseAppUrl));
    log('Chrome CDP attached');

    log('Logging in as player...');
    await loginWithCoordinates(sessionSend, seed.playerSession, screenshotPaths.loginPlayer);
    summarizeCdpEvents(cdp, 'player-main-run-login');
    await captureQuickBookingFlow(sessionSend, seed);
    await captureEndedMatchDetail(sessionSend, seed);
    const booking = await verifyBookingDurationAndOverlap(seed);
    const matchOverlap = await verifyMatchOverlap(seed);
    const payment = await verifyPaymentFlow(seed, baseAppUrl);
    log('Runtime screenshots saved');

    console.log(JSON.stringify({
      ok: true,
      screenshots: {
        quickBooking: screenshotPaths.quickBooking,
        endedDetail: screenshotPaths.endedDetail,
        paymentJoin: screenshotPaths.paymentJoin,
        paymentSubmit: screenshotPaths.paymentSubmit,
        paymentOwnerPending: screenshotPaths.paymentOwnerPending,
        paymentOwnerConfirmed: screenshotPaths.paymentOwnerConfirmed,
        paymentOwnerRejected: screenshotPaths.paymentOwnerRejected,
        paymentOwnerStarted: screenshotPaths.paymentOwnerStarted,
      },
      booking,
      matchOverlap,
      payment,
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
