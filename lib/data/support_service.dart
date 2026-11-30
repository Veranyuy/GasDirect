import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/support_ticket.dart';

/// A refused support write, mapped to something the UI can explain.
class SupportException implements Exception {
  const SupportException(this.code);

  /// `forbidden`, `invalid`, `unavailable`.
  final String code;

  @override
  String toString() => 'SupportException($code)';
}

/// Customer support boundary.
///
/// Customers use [submit] and [myTickets]; the Admin Panel uses [allTickets]
/// and [updateStatus]. Every call runs under the visitor's own JWT and the
/// `x-guest-id` header, so `support_tickets` RLS stays the authority.
abstract class SupportGateway {
  /// Stores one order issue. Ownership, the order code and the depot snapshot
  /// are filled by the database from the order.
  Future<void> submit(SupportTicketDraft draft);

  /// The caller's own tickets, newest first.
  Future<List<SupportTicket>> myTickets();

  /// Every ticket, newest first. RLS only returns rows to an active admin.
  Future<List<SupportTicket>> allTickets({int limit = 200});

  /// Moves one ticket to [status], recording the admin's note.
  Future<SupportTicket> updateStatus(
    String id,
    SupportTicketStatus status, {
    String? note,
  });
}

/// Release fallback when Supabase could not be reached at startup.
class UnavailableSupportGateway implements SupportGateway {
  const UnavailableSupportGateway();

  Never _offline() => throw StateError('GazDirect is offline');

  @override
  Future<void> submit(SupportTicketDraft draft) async => _offline();

  @override
  Future<List<SupportTicket>> myTickets() async => _offline();

  @override
  Future<List<SupportTicket>> allTickets({int limit = 200}) async => _offline();

  @override
  Future<SupportTicket> updateStatus(
    String id,
    SupportTicketStatus status, {
    String? note,
  }) async => _offline();
}

/// In-memory gateway for demo mode and widget tests.
class MockSupportGateway implements SupportGateway {
  MockSupportGateway({List<SupportTicket>? tickets})
    : _tickets = List.of(tickets ?? const <SupportTicket>[]);

  final List<SupportTicket> _tickets;
  int _sequence = 0;

  @override
  Future<void> submit(SupportTicketDraft draft) async {
    final id = 'ticket-${++_sequence}';
    _tickets.insert(
      0,
      SupportTicket(
        id: id,
        orderId: draft.orderId,
        orderCode: draft.orderCode,
        distributorId: draft.distributorId,
        depotName: draft.depotName,
        customerName: draft.customerName,
        customerPhone: draft.customerPhone,
        category: draft.category,
        notes: draft.notes,
        status: SupportTicketStatus.open,
        createdAt: DateTime.now(),
      ),
    );
  }

  @override
  Future<List<SupportTicket>> myTickets() async => List.of(_tickets);

  @override
  Future<List<SupportTicket>> allTickets({int limit = 200}) async =>
      _tickets.take(limit).toList();

  @override
  Future<SupportTicket> updateStatus(
    String id,
    SupportTicketStatus status, {
    String? note,
  }) async {
    final index = _tickets.indexWhere((ticket) => ticket.id == id);
    if (index < 0) throw const SupportException('invalid');
    final current = _tickets[index];
    final updated = SupportTicket(
      id: current.id,
      orderId: current.orderId,
      orderCode: current.orderCode,
      distributorId: current.distributorId,
      depotName: current.depotName,
      customerName: current.customerName,
      customerPhone: current.customerPhone,
      category: current.category,
      notes: current.notes,
      status: status,
      adminNote: (note ?? current.adminNote).trim(),
      createdAt: current.createdAt,
      resolvedAt: status.isResolved ? DateTime.now() : null,
    );
    _tickets[index] = updated;
    return updated;
  }
}

/// Live gateway backed by the `support_tickets` table.
class SupabaseSupportGateway implements SupportGateway {
  SupabaseSupportGateway({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  @override
  Future<void> submit(SupportTicketDraft draft) async {
    try {
      await _client.from('support_tickets').insert(draft.toJson());
    } on PostgrestException catch (error) {
      debugPrint('GazDirect: support ticket refused (${error.code})');
      throw SupportException(switch (error.code) {
        '42501' => 'forbidden',
        '22023' || '23514' || 'P0002' => 'invalid',
        _ => 'unavailable',
      });
    } catch (error) {
      debugPrint('GazDirect: support ticket failed ($error)');
      throw const SupportException('unavailable');
    }
  }

  @override
  Future<List<SupportTicket>> myTickets() async {
    try {
      final rows = await _client
          .from('support_tickets')
          .select()
          .order('created_at', ascending: false)
          .limit(20);
      return [for (final row in rows) SupportTicket.fromJson(row)];
    } catch (error) {
      debugPrint('GazDirect: own support tickets unavailable ($error)');
      throw const SupportException('unavailable');
    }
  }

  @override
  Future<List<SupportTicket>> allTickets({int limit = 200}) async {
    try {
      final rows = await _client
          .from('support_tickets')
          .select()
          .order('created_at', ascending: false)
          .limit(limit);
      return [for (final row in rows) SupportTicket.fromJson(row)];
    } catch (error) {
      debugPrint('GazDirect: support queue unavailable ($error)');
      throw const SupportException('unavailable');
    }
  }

  @override
  Future<SupportTicket> updateStatus(
    String id,
    SupportTicketStatus status, {
    String? note,
  }) async {
    final trimmed = (note ?? '').trim();
    try {
      final row = await _client
          .from('support_tickets')
          .update({
            'status': status.id,
            if (trimmed.isNotEmpty) 'admin_note': trimmed,
          })
          .eq('id', id)
          .select()
          .single();
      return SupportTicket.fromJson(row);
    } on PostgrestException catch (error) {
      debugPrint('GazDirect: support update refused (${error.code})');
      throw SupportException(switch (error.code) {
        '42501' => 'forbidden',
        '22023' || '23514' || 'P0002' || 'PGRST116' => 'invalid',
        _ => 'unavailable',
      });
    } catch (error) {
      debugPrint('GazDirect: support update failed ($error)');
      throw const SupportException('unavailable');
    }
  }
}
