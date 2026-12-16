import 'package:flutter/foundation.dart';

abstract final class AppConfig {
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:8010/api/',
  );

  static const String googleClientId = String.fromEnvironment(
    'GOOGLE_CLIENT_ID',
  );

  static const String googleServerClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
  );

  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');

  static const String supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );

  static const String privacyPolicyUrl = String.fromEnvironment(
    'PRIVACY_POLICY_URL',
    defaultValue: 'https://www.curitalk.app/privacy',
  );
  static const String privacyPolicyUrlEn = String.fromEnvironment(
    'PRIVACY_POLICY_URL_EN',
    defaultValue: 'https://www.curitalk.app/en/privacy',
  );
  static String? get termsOfUseUrl {
    final configured = _optional(
      const String.fromEnvironment('TERMS_OF_USE_URL'),
    );
    if (configured != null) return configured;
    if (defaultTargetPlatform == TargetPlatform.android) return null;
    return 'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/';
  }

  static String? get optionalGoogleClientId => _optional(googleClientId);

  static String? get optionalGoogleServerClientId =>
      _optional(googleServerClientId);

  static String get requiredSupabaseUrl =>
      _required(supabaseUrl, 'SUPABASE_URL');

  static String get requiredSupabasePublishableKey =>
      _required(supabasePublishableKey, 'SUPABASE_PUBLISHABLE_KEY');

  static String privacyPolicyUrlFor({required bool isKorean}) =>
      isKorean ? privacyPolicyUrl : privacyPolicyUrlEn;

  static String? _optional(String value) {
    final String normalized = value.trim();
    return normalized.isEmpty ? null : normalized;
  }

  static String _required(String value, String name) {
    final String normalized = value.trim();
    if (normalized.isEmpty) {
      throw StateError('$name must be provided with --dart-define.');
    }
    return normalized;
  }
}
