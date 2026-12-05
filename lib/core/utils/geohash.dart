/// Minimal geohash encoder (base32), used for proximity queries in Phase 5.
class Geohash {
  const Geohash._();

  static const _base32 = '0123456789bcdefghjkmnpqrstuvwxyz';

  static String encode(double lat, double lng, {int precision = 9}) {
    assert(precision > 0 && precision <= 12);
    var latMin = -90.0, latMax = 90.0, lngMin = -180.0, lngMax = 180.0;
    final buf = StringBuffer();
    var bit = 0, ch = 0;
    var evenBit = true; // even bits encode longitude

    while (buf.length < precision) {
      if (evenBit) {
        final mid = (lngMin + lngMax) / 2;
        if (lng >= mid) {
          ch = (ch << 1) | 1;
          lngMin = mid;
        } else {
          ch = ch << 1;
          lngMax = mid;
        }
      } else {
        final mid = (latMin + latMax) / 2;
        if (lat >= mid) {
          ch = (ch << 1) | 1;
          latMin = mid;
        } else {
          ch = ch << 1;
          latMax = mid;
        }
      }
      evenBit = !evenBit;
      if (++bit == 5) {
        buf.write(_base32[ch]);
        bit = 0;
        ch = 0;
      }
    }
    return buf.toString();
  }
}
