
class PostAuthor {
  const PostAuthor({
    required this.id,
    required this.displayName,
    required this.username,
    this.avatarMediaAssetId,
    this.avatarUrl,
    this.isVerified = false,
  });

  final String id;
  final String displayName;
  final String username;

  /// شناسه Asset تصویر پروفایل نویسنده.
  final int? avatarMediaAssetId;

  /// فیلد قدیمی برای سازگاری موقت.
  /// برای نمایش تصویر از این مقدار استفاده نمی‌شود.
  final String? avatarUrl;

  final bool isVerified;

  factory PostAuthor.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final displayName = json['display_name'];
    final username = json['username'];

    return PostAuthor(
      id: id.toString(),
      displayName: displayName is String ? displayName : 'کاربر',
      username: username is String ? username : 'unknown',
      avatarMediaAssetId: _readAssetId(
        json['avatar_media_asset_id'],
      ),
      isVerified: json['is_verified'] == true,
    );
  }

  static int? _readAssetId(Object? value) {
    if (value is num) {
      final id = value.toInt();
      return id > 0 ? id : null;
    }

    if (value is String) {
      final id = int.tryParse(value);
      return id != null && id > 0 ? id : null;
    }

    return null;
  }
}
