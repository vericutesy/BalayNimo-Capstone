/// A geocoded place (search result or reverse-geocoded pin).
class Place {
  const Place({
    required this.label,
    required this.lat,
    required this.lng,
    this.street = '',
    this.barangay = '',
    this.city = '',
    this.province = '',
    this.zip = '',
  });

  final String label;
  final double lat;
  final double lng;
  final String street;
  final String barangay;
  final String city;
  final String province;
  final String zip;

  /// Short label for chips: first segment of the display name.
  String get shortLabel {
    final i = label.indexOf(',');
    return i > 0 ? label.substring(0, i) : label;
  }

  /// Parses one Nominatim (`format=jsonv2`, `addressdetails=1`) result.
  /// Returns null when coordinates are missing or invalid.
  static Place? fromNominatim(Map<String, dynamic> json) {
    final lat = double.tryParse('${json['lat']}');
    final lng = double.tryParse('${json['lon']}');
    if (lat == null || lng == null) return null;
    final a = (json['address'] as Map?)?.cast<String, dynamic>() ?? const {};

    String pick(List<String> keys) {
      for (final k in keys) {
        final v = a[k];
        if (v is String && v.trim().isNotEmpty) return v.trim();
      }
      return '';
    }

    final road = pick(['road', 'pedestrian', 'residential']);
    final house = pick(['house_number']);
    return Place(
      label:
          (json['display_name'] as String?) ?? (json['name'] as String?) ?? '',
      lat: lat,
      lng: lng,
      street: [house, road].where((s) => s.isNotEmpty).join(' '),
      // In the Philippines Nominatim usually puts the barangay in suburb/quarter.
      barangay:
          pick(['suburb', 'quarter', 'neighbourhood', 'village', 'hamlet']),
      city: pick(['city', 'town', 'municipality', 'city_district']),
      province: pick(['province', 'state_district', 'state']),
      zip: pick(['postcode']),
    );
  }
}
