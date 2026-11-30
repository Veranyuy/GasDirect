/// Why a customer opened a support ticket about an order.
enum SupportCategory {
  delayed('delayed'),
  wrongItem('wrong_item'),
  damagedSeal('damaged_seal'),
  riderIssue('rider_issue'),
  refund('refund'),
  other('other');

  const SupportCategory(this.id);

  /// Value stored in `support_tickets.category`.
  final String id;

  static SupportCategory fromId(String? id) => switch (id) {
    'wrong_item' => wrongItem,
    'damaged_seal' => damagedSeal,
    'rider_issue' => riderIssue,
    'refund' => refund,
    'other' => other,
    _ => delayed,
  };
}

/// Where a ticket sits in the admin queue.
enum SupportTicketStatus {
  open('open'),
  inReview('in_review'),
  resolved('resolved');

  const SupportTicketStatus(this.id);

  final String id;
  bool get isResolved => this == resolved;

  static SupportTicketStatus fromId(String? id) => switch (id) {
    'in_review' => inReview,
    'resolved' => resolved,
    _ => open,
  };
}

/// What the report sheet sends. The database fills the ownership and depot
/// snapshot from the order, so the client never claims them.
class SupportTicketDraft {
  const SupportTicketDraft({
    required this.orderId,
    required this.orderCode,
    required this.category,
    required this.notes,
    this.distributorId = '',
    this.depotName = '',
    this.customerName = '',
    this.customerPhone = '',
  });

  final String orderId;
  final String orderCode;
  final String distributorId;
  final String depotName;
  final String customerName;
  final String customerPhone;
  final SupportCategory category;
  final String notes;

  Map<String, dynamic> toJson() => {
    'order_id': orderId,
    'order_code': orderCode,
    'distributor_id': distributorId.isEmpty ? null : distributorId,
    'depot_name': depotName,
    'customer_name': customerName,
    'customer_phone': customerPhone,
    'category': category.id,
    'notes': notes,
    'status': SupportTicketStatus.open.id,
  };
}

/// One row of `support_tickets`, as the customer or an admin sees it.
class SupportTicket {
  const SupportTicket({
    required this.id,
    required this.orderId,
    required this.orderCode,
    required this.category,
    required this.notes,
    required this.status,
    required this.createdAt,
    this.distributorId = '',
    this.depotName = '',
    this.customerName = '',
    this.customerPhone = '',
    this.adminNote = '',
    this.resolvedAt,
  });

  final String id;
  final String orderId;
  final String orderCode;
  final String distributorId;
  final String depotName;
  final String customerName;
  final String customerPhone;
  final SupportCategory category;
  final String notes;
  final SupportTicketStatus status;
  final String adminNote;
  final DateTime createdAt;
  final DateTime? resolvedAt;

  factory SupportTicket.fromJson(Map<String, dynamic> json) => SupportTicket(
    id: json['id'] as String,
    orderId: json['order_id'] as String? ?? '',
    orderCode: json['order_code'] as String? ?? '',
    distributorId: json['distributor_id'] as String? ?? '',
    depotName: json['depot_name'] as String? ?? '',
    customerName: json['customer_name'] as String? ?? '',
    customerPhone: json['customer_phone'] as String? ?? '',
    category: SupportCategory.fromId(json['category'] as String?),
    notes: json['notes'] as String? ?? '',
    status: SupportTicketStatus.fromId(json['status'] as String?),
    adminNote: json['admin_note'] as String? ?? '',
    createdAt:
        DateTime.tryParse(json['created_at'] as String? ?? '') ??
        DateTime.now(),
    resolvedAt: DateTime.tryParse(json['resolved_at'] as String? ?? ''),
  );
}
