import '../../../core/network/api_client.dart';
import '../../../core/storage/token_storage.dart';
import '../models/auth_response.dart';
import '../models/auth_user.dart';

class AuthRepository {
  AuthRepository({ApiClient? apiClient, TokenStorage? tokenStorage})
    : _apiClient = apiClient ?? ApiClient(),
      _tokenStorage = tokenStorage ?? TokenStorage();

  final ApiClient _apiClient;
  final TokenStorage _tokenStorage;

  Future<AuthUser> register({
    required String username,
    required String displayName,
    required String password,
    String? email,
  }) async {
    final response = await _apiClient.post(
      '/auth/register',
      body: {
        'username': username,
        'display_name': displayName,
        'password': password,
        if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
      },
    );

    final data = response['data'];

    if (data is! Map<String, dynamic>) {
      throw const ApiException('ساختار پاسخ ثبت‌نام نامعتبر است.');
    }

    return AuthUser.fromJson(data);
  }

  Future<AuthResponse> login({
    required String username,
    required String password,
  }) async {
    final response = await _apiClient.post(
      '/auth/login',
      body: {'username': username, 'password': password},
    );

    final data = response['data'];

    if (data is! Map<String, dynamic>) {
      throw const ApiException('ساختار پاسخ ورود نامعتبر است.');
    }

    final authResponse = AuthResponse.fromJson(data);

    await _tokenStorage.saveToken(authResponse.accessToken);

    return authResponse;
  }

  /// اطلاعات کاربر را با توکن ذخیره‌شده از سرور دریافت می‌کند.
  ///
  /// اگر توکنی وجود نداشته باشد یا سرور آن را رد کند، null برمی‌گرداند.
  /// خطاهای دیگر به فراخواننده منتقل می‌شوند.
  Future<AuthUser?> getCurrentUser() async {
    final token = await _tokenStorage.readToken();

    if (token == null || token.isEmpty) {
      return null;
    }

    try {
      final response = await _apiClient.get('/auth/me', token: token);

      final data = response['data'];

      if (data is! Map<String, dynamic>) {
        throw const ApiException(
          'ساختار پاسخ دریافت اطلاعات کاربر نامعتبر است.',
        );
      }

      return AuthUser.fromJson(data);
    } on ApiException catch (error) {
      if (error.statusCode == 401 || error.statusCode == 403) {
        await _tokenStorage.deleteToken();
        return null;
      }

      rethrow;
    }
  }

  Future<void> logout() async {
    await _tokenStorage.deleteToken();
  }

  /// دریافت آخرین اطلاعات پروفایل کاربر از سرور.
  Future<AuthUser> getProfile() async {
    final token = await _tokenStorage.readToken();

    if (token == null || token.isEmpty) {
      throw const ApiException(
        'برای دریافت پروفایل ابتدا وارد حساب کاربری شوید.',
        statusCode: 401,
      );
    }

    final response = await _apiClient.get('/users/me', token: token);

    final data = response['data'];

    if (data is! Map<String, dynamic>) {
      throw const ApiException('ساختار پاسخ پروفایل معتبر نیست.');
    }

    return AuthUser.fromJson(data);
  }

  /// به‌روزرسانی فیلدهای انتخاب‌شده پروفایل در سرور.
  ///
  /// اگر updateBio برابر true باشد، مقدار bio حتی در صورت null
  /// به سرور ارسال می‌شود تا امکان پاک‌کردن بیوگرافی وجود داشته باشد.
  ///
  /// اگر updateAvatar برابر true باشد، شناسه تصویر ارسال می‌شود.
  /// مقدار null برای avatarMediaAssetId به معنی حذف تصویر فعلی است.
  Future<AuthUser> updateProfile({
    String? username,
    String? displayName,
    String? bio,
    bool updateBio = false,
    bool? isPrivate,
    bool updateAvatar = false,
    int? avatarMediaAssetId,
  }) async {
    final token = await _tokenStorage.readToken();

    if (token == null || token.isEmpty) {
      throw const ApiException(
        'برای ویرایش پروفایل ابتدا وارد حساب کاربری شوید.',
        statusCode: 401,
      );
    }

    final body = <String, dynamic>{
      'username': ?username,
      'display_name': ?displayName,
      if (updateBio) 'bio': bio,
      'is_private': ?isPrivate,
      if (updateAvatar) 'avatar_media_asset_id': avatarMediaAssetId,
    };

    if (body.isEmpty) {
      throw const ApiException('حداقل یک فیلد برای ویرایش باید مشخص شود.');
    }

    final response = await _apiClient.patch(
      '/users/me',
      token: token,
      body: body,
    );

    final data = response['data'];

    if (data is! Map<String, dynamic>) {
      throw const ApiException('ساختار پاسخ ویرایش پروفایل معتبر نیست.');
    }

    return AuthUser.fromJson(data);
  }

  Future<String?> readAccessToken() {
    return _tokenStorage.readToken();
  }
}
