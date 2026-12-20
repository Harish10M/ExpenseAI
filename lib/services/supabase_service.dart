import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/constants.dart';
import 'secure_session_storage.dart';

/// Singleton service for Supabase client initialization and access
class SupabaseService {
  SupabaseService._();

  static SupabaseClient get client => Supabase.instance.client;

  /// Profile provisioning is independent of authentication and retried on login.
  static Future<void> ensureProfile() async {
    final user = client.auth.currentUser;
    if (user == null || client.auth.currentSession == null) return;
    try {
      await client
          .from('profiles')
          .upsert(
            {
              'id': user.id,
              'email': user.email,
              'full_name': user.userMetadata?['full_name'],
            },
            onConflict: 'id',
            ignoreDuplicates: true,
          );
    } catch (_) {
      // Authentication remains valid if profile provisioning is unavailable.
    }
  }

  /// Initialize Supabase before creating any authentication or storage providers.
  static Future<void> initialize() async {
    await Supabase.initialize(
      url: supabaseUrl,
      anonKey: supabaseAnonKey,
      authOptions: FlutterAuthClientOptions(
        localStorage: SecureSessionStorage(
          'sb-${Uri.parse(supabaseUrl).host.split('.').first}-auth-token',
        ),
        pkceAsyncStorage: SecurePkceStorage(),
      ),
    );
  }
}
