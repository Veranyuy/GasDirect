import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/cash_reconciliation.dart';

/// The depot's current business day, as the database counts it.
///
/// "Today" is the server's `Africa/Douala` day, never the phone's: a device set
/// to UTC is still on yesterday's date between 23:00 and midnight local, which
/// is exactly when a depot closes the day's cash. The day comes back as a
/// calendar date; pair it with [businessDayWindow] to read that day's orders.
///
/// A failure is not swallowed here: the report that needs the day is already
/// behind its own error handling, and showing another day's cash is worse than
/// showing none.
Future<DateTime> serverBusinessDay(SupabaseClient client) async {
  final result = await client.rpc('business_day');
  final parsed = DateTime.tryParse('$result');
  if (parsed == null) {
    throw StateError('business_day() returned "$result"');
  }
  return cashDayOf(parsed);
}
