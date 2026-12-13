import 'package:flutter/foundation.dart' show kIsWeb;

/// Shared request settings for the free OpenStreetMap services.
///
/// Nominatim and Overpass ask apps to identify themselves. Browsers don't
/// allow setting User-Agent, so on the web the browser's own header and
/// Referer are used instead.
class Net {
  static const appName = 'HoopFinder/1.0 (basketball court finder app)';

  static Map<String, String> headers({bool form = false}) => {
        if (!kIsWeb) 'User-Agent': appName,
        'Accept': 'application/json',
        if (form) 'Content-Type': 'application/x-www-form-urlencoded',
      };

  static const timeout = Duration(seconds: 30);
}
