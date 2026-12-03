import 'package:http/http.dart' as http;

/// Hors Web : pas de CORS, le client HTTP normal suffit.
http.Client createRelayedClient() => http.Client();

/// Hors Web : l'URL audio est lue directement.
String relayMediaUrl(String url) => url;
