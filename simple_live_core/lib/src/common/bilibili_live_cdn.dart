/// Bilibili's API supplies multiple candidate live CDN URLs. Classify by host,
/// not the signed path/query, and preserve provider order inside each group.
bool isBilibiliPcdnUrl(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || !uri.hasAuthority) return false;
  final host = uri.host.toLowerCase();
  return host.contains('mcdn') || host.contains('pcdn');
}

/// When blocking is enabled, never fall back to a classified PCDN endpoint,
/// even if all of the supplied candidates are PCDN.
List<String> selectBilibiliLiveUrls(
  Iterable<String> urls, {
  required bool blockPcdn,
}) {
  final normal = <String>[];
  final pcdn = <String>[];
  final seen = <String>{};
  for (final url in urls) {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        !seen.add(url)) {
      continue;
    }
    if (isBilibiliPcdnUrl(url)) {
      if (!blockPcdn) pcdn.add(url);
    } else {
      normal.add(url);
    }
  }
  return [...normal, ...pcdn];
}
