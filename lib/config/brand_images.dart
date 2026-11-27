/// Brand cylinder photos, bundled with the app.
///
/// Drop real product shots into `assets/images/cylinders/` using the file names
/// in [_files]. The folder is registered in `pubspec.yaml`; a card whose brand
/// has no mapping - or whose file is missing - falls back to the drawn
/// cylinder, so a missing image can never show a broken-image icon.
class BrandImages {
  const BrandImages._();

  static const String _directory = 'assets/images/cylinders';

  /// Keyed by [_slug], so "TotalEnergies", "Total Energies" and "TOTAL" all
  /// resolve to the same file.
  ///
  /// These are the three brands the catalogue carries for now; adding another
  /// is a new photo here plus its `gas_products` row.
  static const Map<String, String> _files = {
    'tradex': 'tradex.png',
    'total': 'total.png',
    'totalenergies': 'total.png',
    'bocom': 'bocom.png',
  };

  static final RegExp _nonAlphanumeric = RegExp('[^a-z0-9]');

  /// Lowercase letters and digits only, so casing, spaces, dots and hyphens in
  /// `gas_products.brand` never decide whether an image is found.
  static String _slug(String brand) =>
      brand.toLowerCase().replaceAll(_nonAlphanumeric, '');

  /// Asset path for [brand], or null when the brand has no bundled photo.
  static String? assetFor(String brand) {
    final file = _files[_slug(brand)];
    return file == null ? null : '$_directory/$file';
  }
}
