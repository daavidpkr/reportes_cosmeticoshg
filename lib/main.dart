import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'firebase_options.dart';
import 'services/firebase_messaging_service.dart';
import 'services/diagnostic_logger.dart';
import 'services/profile_session_service.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
}

Future<void>? _startupFuture;
bool _supabaseInitialized = false;

Future<void> main() => _startupFuture ??= _bootstrap();

Future<void> _bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  await DiagnosticLogger.instance.initialize();

  try {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
        FirebaseMessaging.onBackgroundMessage(
          firebaseMessagingBackgroundHandler,
        );
        await FirebaseMessagingService.instance.initialize();
      } catch (error, stackTrace) {
        if (kDebugMode) {
          debugPrint('Firebase Messaging no pudo inicializarse: $error');
          debugPrintStack(stackTrace: stackTrace);
        }
      }
    }

    await dotenv.load(fileName: 'env');
    final url = dotenv.env['SUPABASE_URL']?.trim() ?? '';
    final anonKey = dotenv.env['SUPABASE_ANON_KEY']?.trim() ?? '';

    if (!_esUrlSupabaseValida(url) || anonKey.isEmpty) {
      throw const FormatException(
        'Completa SUPABASE_URL y SUPABASE_ANON_KEY en el archivo env.',
      );
    }

    final profileStorage = ProfileSessionStorage();
    ProfileSessionService.instance.configure(url: url, publishableKey: anonKey);
    if (!_supabaseInitialized) {
      await Supabase.initialize(
        url: url,
        publishableKey: anonKey,
        authOptions: FlutterAuthClientOptions(localStorage: profileStorage),
      );
      _supabaseInitialized = true;
    }
    runApp(const CosmeticosHGApp());
  } catch (error) {
    if (kDebugMode) {
      debugPrint('Inicializacion no disponible: ${error.runtimeType}');
    }
    runApp(const _ErrorConfiguracionApp());
    _startupFuture = null;
  }
}

bool _esUrlSupabaseValida(String valor) {
  final uri = Uri.tryParse(valor);
  return uri != null &&
      uri.scheme == 'https' &&
      uri.host.endsWith('.supabase.co');
}

/// Cliente compartido para los servicios y pantallas de la aplicación.
SupabaseClient get supabase => Supabase.instance.client;

class _ErrorConfiguracionApp extends StatelessWidget {
  const _ErrorConfiguracionApp();

  @override
  Widget build(BuildContext context) => const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.cloud_off, size: 52, color: Colors.red),
                  SizedBox(height: 16),
                  Text(
                    'No se pudo iniciar la aplicación',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Puedes reintentar o iniciar sesión nuevamente. '
                    'Los datos cifrados incompatibles no se muestran ni se exponen.',
                    textAlign: TextAlign.center,
                  ),
                  SizedBox(height: 16),
                  FilledButton(
                    onPressed: main,
                    child: Text('Reintentar'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}
