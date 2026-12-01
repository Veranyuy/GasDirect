/// Why a depot turned an incoming order down.
///
/// The code is what `orders.decline_code` stores; the label is translated on
/// the screen, so an English-speaking depot and a French-speaking customer
/// read the same answer. `other` carries the depot's own note instead.
enum DepotDeclineReason {
  outOfStock('out_of_stock'),
  closingSoon('closing_soon'),
  noRider('no_rider'),
  other('other');

  const DepotDeclineReason(this.code);

  /// Value stored in `orders.decline_code`.
  final String code;

  /// The reason behind a stored code, or null for a row nobody declined.
  static DepotDeclineReason? fromCode(String? code) {
    if (code == null) return null;
    for (final reason in values) {
      if (reason.code == code) return reason;
    }
    return null;
  }
}
