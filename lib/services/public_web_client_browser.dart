import 'package:http/http.dart' as http;

import 'web_relay.dart';

/// Sur Web, les pages de paroles passent par le relais Vercel (CORS) ;
/// c'est lui qui applique les règles HTTPS / IP publiques / 2 Mo.
http.Client createPublicWebClient() => createRelayedClient();
