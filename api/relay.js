// Relais HTTP de la version Web (fonction Node Vercel : /api/relay?url=...).
// Appelé par lib/services/web_relay_browser.dart.
//
// Le navigateur ne peut pas appeler YouTube ni les sites de paroles (CORS).
// L'app web envoie donc ses requêtes ici ; le relais les rejoue côté serveur.
// Ce n'est pas un proxy ouvert :
//   - seules les pages de la même origine peuvent l'utiliser ;
//   - API YouTube : liste fermée d'hôtes, GET/POST ;
//   - audio (*.googlevideo.com) : GET/HEAD en flux, en-tête Range transmis ;
//   - autres sites (paroles) : HTTPS port 443, GET, adresses IP publiques
//     uniquement, réponse limitée à 2 Mo ;
//   - redirections suivies à la main (3 au plus) et revérifiées à chaque saut.
'use strict';

const dns = require('node:dns').promises;
const net = require('node:net');
const { Readable } = require('node:stream');

const YOUTUBE_API_HOSTS = new Set([
  'www.youtube.com',
  'youtube.com',
  'm.youtube.com',
  'music.youtube.com',
  'youtubei.googleapis.com',
]);
const MAX_REDIRECTS = 3;
const MAX_PAGE_BYTES = 2 * 1024 * 1024;
const MAX_REQUEST_BODY = 256 * 1024;
const API_TIMEOUT_MS = 20000;

// En-têtes que l'app peut faire transmettre (via x-relay-headers).
const FORWARDABLE = new Set([
  'accept',
  'accept-language',
  'content-type',
  'cookie',
  'range',
  'user-agent',
  'origin',
  'referer',
  'x-goog-visitor-id',
  'x-youtube-client-name',
  'x-youtube-client-version',
]);
const PASSBACK = [
  'content-type',
  'content-length',
  'content-range',
  'accept-ranges',
  'last-modified',
  'etag',
];

const blocked = new net.BlockList();
for (const [addr, prefix] of [
  ['0.0.0.0', 8], ['10.0.0.0', 8], ['100.64.0.0', 10], ['127.0.0.0', 8],
  ['169.254.0.0', 16], ['172.16.0.0', 12], ['192.0.0.0', 24], ['192.0.2.0', 24],
  ['192.168.0.0', 16], ['198.18.0.0', 15], ['198.51.100.0', 24],
  ['203.0.113.0', 24], ['224.0.0.0', 4], ['240.0.0.0', 4],
]) blocked.addSubnet(addr, prefix, 'ipv4');
for (const [addr, prefix] of [
  // Pas de ::ffff:0:0/96 : BlockList y range toutes les IPv4, publiques
  // comprises. Les IPv4 mappées en IPv6 sont déjà vérifiées contre les
  // règles IPv4 ci-dessus.
  ['::', 128], ['::1', 128], ['64:ff9b::', 96],
  ['100::', 64], ['2001:db8::', 32], ['fc00::', 7], ['fe80::', 10], ['ff00::', 8],
]) blocked.addSubnet(addr, prefix, 'ipv6');

class RelayError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

/** Catégorie de l'URL cible : 'youtube', 'media' ou 'page'. */
function classify(target) {
  if (target.protocol !== 'https:') throw new RelayError(400, 'HTTPS uniquement');
  if (target.port && target.port !== '443') throw new RelayError(400, 'Port non autorisé');
  if (target.username || target.password) throw new RelayError(400, 'Identifiants refusés');
  const host = target.hostname.toLowerCase();
  if (YOUTUBE_API_HOSTS.has(host)) return 'youtube';
  if (host.endsWith('.googlevideo.com')) return 'media';
  return 'page';
}

async function assertPublicHost(hostname) {
  const host = hostname.replace(/^\[|\]$/g, '');
  const addresses = net.isIP(host)
    ? [{ address: host, family: net.isIP(host) }]
    : await dns.lookup(host, { all: true, verbatim: true });
  if (addresses.length === 0) throw new RelayError(502, 'Hôte introuvable');
  for (const { address, family } of addresses) {
    if (blocked.check(address, family === 6 ? 'ipv6' : 'ipv4')) {
      throw new RelayError(403, 'Adresse non publique refusée');
    }
  }
}

function isSameOrigin(req) {
  const site = req.headers['sec-fetch-site'];
  if (site) return site === 'same-origin';
  const source = req.headers.origin || req.headers.referer;
  if (!source) return false;
  try {
    return new URL(source).host === req.headers.host;
  } catch {
    return false;
  }
}

function forwardedHeaders(req, kind) {
  const out = {};
  const raw = req.headers['x-relay-headers'];
  if (raw) {
    let parsed;
    try {
      parsed = JSON.parse(raw);
    } catch {
      throw new RelayError(400, 'x-relay-headers invalide');
    }
    for (const [key, value] of Object.entries(parsed || {})) {
      const name = key.toLowerCase();
      if (FORWARDABLE.has(name) && typeof value === 'string') out[name] = value;
    }
  }
  // Le lecteur audio du navigateur envoie Range directement.
  if (req.headers.range && !out.range) out.range = req.headers.range;
  if (kind === 'page') {
    delete out.cookie;
    delete out.origin;
    delete out.referer;
  }
  if (!out['user-agent']) {
    out['user-agent'] =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36';
  }
  return out;
}

async function readBody(req) {
  const chunks = [];
  let size = 0;
  for await (const chunk of req) {
    size += chunk.length;
    if (size > MAX_REQUEST_BODY) throw new RelayError(413, 'Corps de requête trop gros');
    chunks.push(chunk);
  }
  return Buffer.concat(chunks);
}

function allowedMethods(kind) {
  return kind === 'youtube' ? ['GET', 'HEAD', 'POST'] : ['GET', 'HEAD'];
}

async function handler(req, res) {
  try {
    if (!isSameOrigin(req)) throw new RelayError(403, 'Origine refusée');

    const params = new URL(req.url, 'http://relay.local').searchParams;
    const rawTarget = params.get('url');
    if (!rawTarget || rawTarget.length > 8192) throw new RelayError(400, 'Paramètre url manquant');
    let target;
    try {
      target = new URL(rawTarget);
    } catch {
      throw new RelayError(400, 'URL invalide');
    }

    let method = req.method.toUpperCase();
    let kind = classify(target);
    if (!allowedMethods(kind).includes(method)) throw new RelayError(405, 'Méthode refusée');
    const headers = forwardedHeaders(req, kind);
    let body = method === 'POST' ? await readBody(req) : undefined;

    let upstream;
    for (let hop = 0; ; hop++) {
      if (kind === 'page') await assertPublicHost(target.hostname);
      upstream = await fetch(target, {
        method,
        headers,
        body,
        redirect: 'manual',
        signal: kind === 'media' ? undefined : AbortSignal.timeout(API_TIMEOUT_MS),
      });
      const location = upstream.headers.get('location');
      if (upstream.status < 300 || upstream.status >= 400 || !location) break;
      if (hop >= MAX_REDIRECTS) throw new RelayError(508, 'Trop de redirections');
      upstream.body?.cancel();
      const next = new URL(location, target);
      const nextKind = classify(next);
      // Une redirection ne fait pas passer d'un hôte YouTube/audio à un
      // site quelconque en gardant cookies et méthode.
      if (kind !== 'page' && nextKind === 'page') throw new RelayError(403, 'Redirection refusée');
      if (upstream.status === 303 || (upstream.status <= 302 && method === 'POST')) {
        method = 'GET';
        body = undefined;
      }
      target = next;
      kind = nextKind;
    }

    res.statusCode = upstream.status;
    for (const name of PASSBACK) {
      const value = upstream.headers.get(name);
      if (value) res.setHeader(name, value);
    }
    // fetch() décompresse gzip/br : la taille annoncée par l'amont est celle
    // du corps compressé, et ferait tronquer la réponse par le navigateur.
    if (upstream.headers.get('content-encoding')) res.removeHeader('content-length');
    // youtube_explode lit les cookies de la page vidéo ; le navigateur ne
    // montre jamais set-cookie au code, on les renvoie sous un autre nom
    // (le navigateur ne les enregistre donc pas).
    if (kind === 'youtube') {
      const cookies = upstream.headers.getSetCookie();
      if (cookies.length) res.setHeader('x-relay-set-cookie', cookies.join(', '));
    }
    res.setHeader('cache-control', 'no-store');
    res.setHeader('x-content-type-options', 'nosniff');
    // Une page tierce relayée ne doit jamais s'exécuter comme document du site.
    res.setHeader('content-security-policy', "default-src 'none'; sandbox");

    if (!upstream.body || method === 'HEAD') {
      res.end();
      return;
    }
    if (kind === 'page') {
      const declared = Number(upstream.headers.get('content-length'));
      if (declared > MAX_PAGE_BYTES) {
        upstream.body.cancel();
        throw new RelayError(413, 'Page trop grosse');
      }
      res.removeHeader('content-length');
    }

    let sent = 0;
    const stream = Readable.fromWeb(upstream.body);
    stream.on('data', (chunk) => {
      sent += chunk.length;
      if (kind === 'page' && sent > MAX_PAGE_BYTES) {
        stream.destroy();
        res.destroy();
        return;
      }
      if (!res.write(chunk)) {
        stream.pause();
        res.once('drain', () => stream.resume());
      }
    });
    stream.on('end', () => res.end());
    stream.on('error', () => res.destroy());
    res.on('close', () => stream.destroy());
  } catch (error) {
    const status = error instanceof RelayError ? error.status : 502;
    if (!res.headersSent) {
      res.statusCode = status;
      res.setHeader('content-type', 'text/plain; charset=utf-8');
      res.setHeader('cache-control', 'no-store');
      res.end(error instanceof RelayError ? error.message : 'Erreur du relais');
    } else {
      res.destroy();
    }
  }
}

module.exports = handler;
module.exports.classify = classify;
module.exports.isSameOrigin = isSameOrigin;
