import 'dart:convert';

import 'package:http/http.dart' as http;

/// Adresse du relais. Par défaut `/api/relay` sur le même site (Vercel) ;
/// remplaçable au build : `--dart-define=RELAY_URL=https://.../api/relay`.
const String _relayOverride = String.fromEnvironment('RELAY_URL');

Uri get _relayEndpoint => _relayOverride.isNotEmpty
    ? Uri.parse(_relayOverride)
    : Uri.base.resolve('/api/relay');

Uri relayUri(Uri target) =>
    _relayEndpoint.replace(queryParameters: {'url': target.toString()});

/// URL audio lisible par le navigateur : le flux passe par le relais
/// (les URL googlevideo sont liées à l'adresse IP qui les a obtenues).
String relayMediaUrl(String url) => relayUri(Uri.parse(url)).toString();

http.Client createRelayedClient() => RelayClient(http.Client());

/// Client HTTP qui envoie chaque requête au relais.
///
/// Les en-têtes d'origine (User-Agent, Cookie…, interdits au navigateur)
/// voyagent en JSON dans `x-relay-headers`. La réponse garde la requête
/// d'origine, pour que les bibliothèques (youtube_explode) voient l'URL réelle.
class RelayClient extends http.BaseClient {
  RelayClient(this._inner);

  final http.Client _inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final body = await request.finalize().toBytes();
    final relayed = http.Request(request.method, relayUri(request.url))
      ..headers['x-relay-headers'] = jsonEncode(request.headers);
    if (body.isNotEmpty) {
      relayed
        ..headers['content-type'] = 'application/octet-stream'
        ..bodyBytes = body;
    }
    final response = await _inner.send(relayed);
    final headers = Map<String, String>.of(response.headers);
    // Le navigateur masque set-cookie ; le relais le renvoie sous ce nom.
    final cookies = headers.remove('x-relay-set-cookie');
    if (cookies != null) headers['set-cookie'] = cookies;
    return http.StreamedResponse(
      response.stream,
      response.statusCode,
      contentLength: response.contentLength,
      request: request,
      headers: headers,
      reasonPhrase: response.reasonPhrase,
    );
  }

  @override
  void close() => _inner.close();
}
