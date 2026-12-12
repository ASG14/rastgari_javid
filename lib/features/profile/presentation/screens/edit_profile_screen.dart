import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../core/design/design.dart';
import '../../../../core/ui/app_snackbar.dart';
import '../../../auth/data/auth_repository.dart';
import '../../../auth/models/auth_user.dart';
import '../../../media/data/media_upload_repository.dart';
import '../../../media/utils/media_asset_url.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({
    super.key,
    required this.user,
    required this.authRepository,
  });

  final AuthUser user;
  final AuthRepository authRepository;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _usernameController;
  late final TextEditingController _displayNameController;
  late final TextEditingController _bioController;

  final MediaUploadRepository _mediaUploadRepository = MediaUploadRepository();

  late bool _isPrivate;

  PlatformFile? _selectedAvatar;
  Uint8List? _selectedAvatarBytes;
  bool _shouldRemoveAvatar = false;

  bool _isSaving = false;
  bool _isUploadingAvatar = false;

  int _uploadedBytes = 0;
  int _totalBytes = 0;

  @override
  void initState() {
    super.initState();

    _usernameController = TextEditingController(text: widget.user.username);

    _displayNameController = TextEditingController(
      text: widget.user.displayName,
    );

    _bioController = TextEditingController(text: widget.user.bio ?? '');

    _isPrivate = widget.user.isPrivate;
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _displayNameController.dispose();
    _bioController.dispose();
    _mediaUploadRepository.close();
    super.dispose();
  }

  String? _validateUsername(String? value) {
    final username = value?.trim() ?? '';

    if (!RegExp(r'^[A-Za-z0-9_]{3,30}$').hasMatch(username)) {
      return 'نام کاربری باید ۳ تا ۳۰ کاراکتر انگلیسی، عدد یا زیرخط باشد.';
    }

    return null;
  }

  String? _validateDisplayName(String? value) {
    final displayName = value?.trim() ?? '';

    if (displayName.isEmpty) {
      return 'نام نمایشی را وارد کن.';
    }

    if (displayName.length > 100) {
      return 'نام نمایشی نباید بیشتر از ۱۰۰ کاراکتر باشد.';
    }

    return null;
  }

  String? _validateBio(String? value) {
    if ((value ?? '').length > 500) {
      return 'توضیحات نباید بیشتر از ۵۰۰ کاراکتر باشد.';
    }

    return null;
  }

  Future<void> _pickAvatar() async {
    if (_isSaving) return;

    try {
      // file_picker 13.x: انتخاب مستقیم یک فایل
      final file = await FilePicker.pickFile(type: FileType.image);

      if (!mounted || file == null) return;

      // در نسخه 13، bytes یک getter نیست.
      final bytes = await file.readAsBytes();

      if (!mounted) return;

      if (bytes.isEmpty) {
        AppSnackbar.show(context, 'تصویر انتخاب‌شده خالی است.');
        return;
      }

      // length در نسخه 13 یک Future<int?> است.
      final fileLength = file.lengthSync() ?? await file.length();

      if (!mounted) return;

      if (fileLength == null || fileLength <= 0) {
        AppSnackbar.show(context, 'اندازه تصویر انتخاب‌شده قابل تشخیص نیست.');
        return;
      }

      setState(() {
        _selectedAvatar = file;
        _selectedAvatarBytes = bytes;
        _totalBytes = fileLength;
        _shouldRemoveAvatar = false;
      });
    } catch (error) {
      if (!mounted) return;

      AppSnackbar.show(context, 'انتخاب تصویر انجام نشد: $error');
    }
  }

  void _removeAvatar() {
    if (_isSaving) return;

    setState(() {
      _selectedAvatar = null;
      _selectedAvatarBytes = null;
      _shouldRemoveAvatar = true;
      _uploadedBytes = 0;
      _totalBytes = 0;
    });
  }

  Widget _buildDefaultAvatar() {
    final colors = Theme.of(context).colorScheme;

    return CircleAvatar(
      radius: 42,
      backgroundColor: colors.primaryContainer,
      foregroundColor: colors.onPrimaryContainer,
      child: const Icon(Icons.person_outline_rounded, size: 44),
    );
  }

  Widget _buildAvatarPreview() {
    final selectedBytes = _selectedAvatarBytes;

    if (selectedBytes != null) {
      return ClipOval(
        child: Image.memory(
          selectedBytes,
          width: 84,
          height: 84,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) {
            return _buildDefaultAvatar();
          },
        ),
      );
    }

    final avatarUrl = _shouldRemoveAvatar
        ? null
        : MediaAssetUrl.thumbnail(widget.user.avatarMediaAssetId);

    if (avatarUrl == null) {
      return _buildDefaultAvatar();
    }

    return ClipOval(
      child: Image.network(
        avatarUrl,
        width: 84,
        height: 84,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          return _buildDefaultAvatar();
        },
      ),
    );
  }

  Widget _buildAvatarSection() {
    final hasCurrentAvatar = widget.user.avatarMediaAssetId != null;

    final hasSelectedAvatar = _selectedAvatar != null;

    final canRemoveAvatar = hasCurrentAvatar || hasSelectedAvatar;

    return Card(
      elevation: 0,
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s5),
        child: Column(
          children: [
            _buildAvatarPreview(),
            const SizedBox(height: AppSpacing.s3),
            Text(
              'تصویر پروفایل',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: AppSpacing.s2),
            Text(
              _selectedAvatar != null
                  ? _selectedAvatar!.name
                  : _shouldRemoveAvatar
                  ? 'تصویر پروفایل پس از ذخیره حذف می‌شود.'
                  : 'تصویری انتخاب کن تا در پروفایل تو نمایش داده شود.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.s4),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: AppSpacing.s3,
              runSpacing: AppSpacing.s2,
              children: [
                OutlinedButton.icon(
                  onPressed: _isSaving ? null : _pickAvatar,
                  icon: const Icon(Icons.photo_library_outlined),
                  label: Text(
                    hasCurrentAvatar || hasSelectedAvatar
                        ? 'تغییر تصویر'
                        : 'انتخاب تصویر',
                  ),
                ),
                if (canRemoveAvatar)
                  TextButton.icon(
                    onPressed: _isSaving ? null : _removeAvatar,
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: const Text('حذف تصویر'),
                  ),
              ],
            ),
            if (_isUploadingAvatar) ...[
              const SizedBox(height: AppSpacing.s4),
              LinearProgressIndicator(
                value: _totalBytes > 0
                    ? (_uploadedBytes / _totalBytes).clamp(0.0, 1.0)
                    : null,
              ),
              const SizedBox(height: AppSpacing.s2),
              Text(
                'در حال آپلود تصویر: '
                '${_totalBytes > 0 ? ((_uploadedBytes / _totalBytes) * 100).round() : 0}٪',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<int> _uploadSelectedAvatar() async {
    final file = _selectedAvatar;

    if (file == null) {
      throw StateError('تصویری برای آپلود انتخاب نشده است.');
    }

    final token = await widget.authRepository.readAccessToken();

    if (token == null || token.isEmpty) {
      throw StateError('نشست کاربری معتبر نیست. دوباره وارد حساب کاربری شو.');
    }

    if (mounted) {
      setState(() {
        _isUploadingAvatar = true;
        _uploadedBytes = 0;
      });
    }

    try {
      // uploadFile مستقیماً Future<int> برمی‌گرداند.
      // این متد خودش فایل را می‌خواند و آماده‌شدن Asset را بررسی می‌کند.
      return await _mediaUploadRepository.uploadFile(
        file: file,
        token: token,
        onProgress: (uploadedBytes, totalBytes) {
          if (!mounted) return;

          setState(() {
            _uploadedBytes = uploadedBytes;
            _totalBytes = totalBytes;
          });
        },
      );
    } finally {
      if (mounted) {
        setState(() {
          _isUploadingAvatar = false;
        });
      }
    }
  }

  Future<void> _saveProfile() async {
    if (_isSaving || !_formKey.currentState!.validate()) {
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _isSaving = true;
    });

    try {
      final username = _usernameController.text.trim();
      final displayName = _displayNameController.text.trim();
      final bioText = _bioController.text.trim();

      var updateAvatar = false;
      int? avatarMediaAssetId;

      if (_selectedAvatar != null) {
        // ابتدا آپلود کامل می‌شود؛ سپس شناسه به پروفایل متصل می‌شود.
        avatarMediaAssetId = await _uploadSelectedAvatar();
        updateAvatar = true;
      } else if (_shouldRemoveAvatar) {
        updateAvatar = true;
        avatarMediaAssetId = null;
      }

      final updatedUser = await widget.authRepository.updateProfile(
        username: username,
        displayName: displayName,
        bio: bioText.isEmpty ? null : bioText,
        updateBio: true,
        isPrivate: _isPrivate,
        updateAvatar: updateAvatar,
        avatarMediaAssetId: avatarMediaAssetId,
      );

      if (!mounted) return;

      Navigator.of(context).pop(updatedUser);
    } catch (error) {
      if (!mounted) return;

      AppSnackbar.show(context, 'ذخیره تغییرات انجام نشد: $error');
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _isUploadingAvatar = false;
        });
      }
    }
  }

  Widget _buildPrivacySection(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Card(
      elevation: 0,
      color: colors.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'حریم خصوصی حساب',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.s4),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: _isPrivate,
              onChanged: _isSaving
                  ? null
                  : (value) {
                      setState(() {
                        _isPrivate = value;
                      });
                    },
              title: Text(
                _isPrivate ? 'حساب خصوصی' : 'حساب عمومی',
                style: AppTypography.t6,
              ),
              subtitle: Text(
                _isPrivate
                    ? 'برای مشاهده محتوای اختصاصی حساب شما، کاربران باید درخواست دنبال‌کردن بدهند.'
                    : 'همه کاربران می‌توانند محتوای عمومی پروفایل شما را مشاهده کنند.',
              ),
              secondary: Icon(
                _isPrivate ? Icons.lock_outline_rounded : Icons.public_rounded,
              ),
            ),
            const SizedBox(height: AppSpacing.s3),
            Text(
              'تغییر این گزینه پس از ذخیره‌سازی اعمال می‌شود.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ویرایش پروفایل')),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.s6),
            children: [
              _buildAvatarSection(),
              const SizedBox(height: AppSpacing.s6),
              TextFormField(
                controller: _displayNameController,
                decoration: const InputDecoration(
                  labelText: 'نام نمایشی',
                  hintText: 'نامی که دیگران می‌بینند',
                  prefixIcon: Icon(Icons.person_outline),
                  border: OutlineInputBorder(),
                ),
                textInputAction: TextInputAction.next,
                maxLength: 100,
                validator: _validateDisplayName,
              ),
              const SizedBox(height: AppSpacing.s4),
              TextFormField(
                controller: _usernameController,
                decoration: const InputDecoration(
                  labelText: 'نام کاربری',
                  prefixIcon: Icon(Icons.alternate_email),
                  border: OutlineInputBorder(),
                ),
                textInputAction: TextInputAction.next,
                autocorrect: false,
                validator: _validateUsername,
              ),
              const SizedBox(height: AppSpacing.s5),
              TextFormField(
                controller: _bioController,
                decoration: const InputDecoration(
                  labelText: 'درباره من',
                  hintText: 'چند جمله درباره خودت بنویس...',
                  prefixIcon: Icon(Icons.notes_outlined),
                  border: OutlineInputBorder(),
                  alignLabelWithHint: true,
                ),
                minLines: 3,
                maxLines: 5,
                maxLength: 500,
                validator: _validateBio,
              ),
              const SizedBox(height: AppSpacing.s6),
              _buildPrivacySection(context),
              const SizedBox(height: AppSpacing.s7),
              FilledButton.icon(
                onPressed: _isSaving ? null : _saveProfile,
                icon: _isSaving
                    ? const SizedBox(
                        width: AppSpacing.s6,
                        height: AppSpacing.s6,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined),
                label: Text(
                  _isUploadingAvatar
                      ? 'در حال آپلود تصویر...'
                      : _isSaving
                      ? 'در حال ذخیره...'
                      : 'ذخیره تغییرات',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
