/// Supabase project credentials for GazDirect.
///
/// The publishable (anon) key is safe to ship in a client app — it only grants
/// what the table policies allow. Override at build time with:
///   flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
class SupabaseConfig {
  const SupabaseConfig._();

  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://yqbamwkshtofusdnsowy.supabase.co',
  );

  static const String publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_75b1xkcPuycuAN5cqIzHMA__OdE2gIq',
  );
}
