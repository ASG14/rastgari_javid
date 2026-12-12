import '../../../core/config/api_config.dart';

class MediaAssetUrl {
  MediaAssetUrl._();

  static String? thumbnail(int? assetId) {
    if (assetId == null || assetId < 1) {
      return null;
    }

    return Uri.parse('${ApiConfig.baseUrl}/media/$assetId')
        .replace(queryParameters: const {'variant': 'thumbnail'})
        .toString();
  }
}
