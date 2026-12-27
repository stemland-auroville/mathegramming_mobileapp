import 'dart:convert';
import 'dart:io';

/// The address of this web page, or null in the app.
Uri? get pageAddress => null;

void clearPageAddress() {}

/// Reads a text file from the website. Null on the web, which is up to date
/// already.
Future<String?> fetchLatest(Uri address) async {
  const patience = Duration(seconds: 10);
  final client = HttpClient()..connectionTimeout = patience;
  try {
    final response = await (await client.getUrl(address)).close().timeout(patience);
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('status ${response.statusCode}', uri: address);
    }
    return await utf8.decodeStream(response).timeout(patience);
  } finally {
    client.close(force: true);
  }
}
