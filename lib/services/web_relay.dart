/// Accès réseau qui contourne CORS sur la version Web.
///
/// Sur Web, les requêtes passent par le relais Vercel `/api/relay`
/// (voir `api/relay.js`). Ailleurs, client HTTP normal et URL inchangées.
library;

export 'web_relay_stub.dart' if (dart.library.js_interop) 'web_relay_browser.dart';
