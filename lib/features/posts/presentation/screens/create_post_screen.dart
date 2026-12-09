import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../core/design/design.dart';
import '../../../auth/data/auth_repository.dart';
import '../../../media/data/media_upload_repository.dart';
import '../../data/posts_repository.dart';
import '../../models/post.dart';

class CreatePostScreen extends StatefulWidget {
  const CreatePostScreen({
    super.key,
    required this.authRepository,
    required this.onPostCreated,
  });

  final AuthRepository authRepository;
  final ValueChanged<Post> onPostCreated;

  @override
  State<CreatePostScreen> createState() => _CreatePostScreenState();
}

class _CreatePostScreenState extends State<CreatePostScreen> {
  final _contentController = TextEditingController();
  final _postsRepository = PostsRepository();
  final _mediaUploadRepository = MediaUploadRepository();

  final List<PlatformFile> _selectedFiles = [];
  final List<int> _selectedFileSizes = [];

  bool _isSubmitting = false;
  bool _isPickingFiles = false;

  String? _errorMessage;
  String? _uploadStatus;

  double _uploadProgress = 0;

  static const int _maxMediaCount = 10;
  static const int _maxImageSize = 20 * 1024 * 1024;
  static const int _maxVideoSize = 1024 * 1024 * 1024;

  static const Set<String> _imageExtensions = {
    'jpg',
    'jpeg',
    'png',
    'webp',
    'gif',
    'avif',
    'bmp',
  };

  static const Set<String> _videoExtensions = {
    'mp4',
    'm4v',
    'mov',
    'webm',
    'ogv',
  };

  @override
  void dispose() {
    _contentController.dispose();
    _mediaUploadRepository.close();
    super.dispose();
  }

  Future<int?> _getFileSize(PlatformFile file) async {
    final syncSize = file.lengthSync();

    if (syncSize != null) {
      return syncSize;
    }

    return file.length();
  }

  Future<void> _pickMedia() async {
    if (_isPickingFiles || _isSubmitting) return;

    if (_selectedFiles.length >= _maxMediaCount) {
      _showError('هر پست حداکثر می‌تواند ۱۰ رسانه داشته باشد.');
      return;
    }

    setState(() {
      _isPickingFiles = true;
      _errorMessage = null;
    });

    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: [..._imageExtensions, ..._videoExtensions],
      );

      if (!mounted || files.isEmpty) return;

      final remaining = _maxMediaCount - _selectedFiles.length;
      final accepted = <PlatformFile>[];
      final acceptedSizes = <int>[];
      final errors = <String>[];

      if (files.length > remaining) {
        errors.add(
          'در این مرحله فقط می‌توانی $remaining رسانه دیگر اضافه کنی.',
        );
      }

      for (final file in files.take(remaining)) {
        final extension = _extension(file.name);

        final isImage = _imageExtensions.contains(extension);
        final isVideo = _videoExtensions.contains(extension);

        if (!isImage && !isVideo) {
          errors.add('فرمت ${file.name} پشتیبانی نمی‌شود.');
          continue;
        }

        final fileSize = await _getFileSize(file);

        if (!mounted) return;

        if (fileSize == null || fileSize <= 0) {
          errors.add('اندازه فایل ${file.name} قابل تشخیص نیست.');
          continue;
        }

        final maximumSize = isImage ? _maxImageSize : _maxVideoSize;

        if (fileSize > maximumSize) {
          errors.add(
            isImage
                ? 'حجم عکس ${file.name} نباید بیشتر از ۲۰ مگابایت باشد.'
                : 'حجم ویدیو ${file.name} نباید بیشتر از یک گیگابایت باشد.',
          );
          continue;
        }

        final alreadySelected = _selectedFiles.any(
          (selected) => selected.name == file.name,
        );

        final alreadyAccepted = accepted.any(
          (selected) => selected.name == file.name,
        );

        if (alreadySelected || alreadyAccepted) {
          continue;
        }

        accepted.add(file);
        acceptedSizes.add(fileSize);
      }

      if (!mounted) return;

      setState(() {
        _selectedFiles.addAll(accepted);
        _selectedFileSizes.addAll(acceptedSizes);

        if (errors.isNotEmpty) {
          _errorMessage = errors.join('\n');
        }
      });
    } catch (error) {
      if (mounted) {
        _showError('انتخاب رسانه ناموفق بود: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _isPickingFiles = false);
      }
    }
  }

  void _removeMedia(int index) {
    if (_isSubmitting) return;

    setState(() {
      _selectedFiles.removeAt(index);
      _selectedFileSizes.removeAt(index);
      _errorMessage = null;
    });
  }

  Future<void> _submitPost() async {
    if (_isSubmitting) return;

    final content = _contentController.text.trim();

    if (content.isEmpty) {
      _showError('لطفاً متن پست را وارد کن.');
      return;
    }

    if (content.length > 10000) {
      _showError('متن پست نمی‌تواند بیشتر از ۱۰۰۰۰ کاراکتر باشد.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
      _uploadProgress = 0;
      _uploadStatus = _selectedFiles.isEmpty
          ? 'در حال انتشار نوشته...'
          : 'در حال آماده‌سازی رسانه‌ها...';
    });

    try {
      final token = await widget.authRepository.readAccessToken();

      if (token == null || token.isEmpty) {
        throw Exception(
          'نشست کاربری معتبر نیست. لطفاً دوباره وارد حساب کاربری شو.',
        );
      }

      final mediaAttachments = <Map<String, dynamic>>[];

      for (var index = 0; index < _selectedFiles.length; index++) {
        final file = _selectedFiles[index];

        if (!mounted) return;

        setState(() {
          _uploadStatus =
              'در حال ارسال رسانه ${index + 1} از ${_selectedFiles.length}: '
              '${file.name}';
        });

        final assetId = await _mediaUploadRepository.uploadFile(
          file: file,
          token: token,
          onProgress: (uploadedBytes, totalBytes) {
            if (!mounted) return;

            final currentFileProgress = totalBytes <= 0
                ? 0.0
                : uploadedBytes / totalBytes;

            setState(() {
              _uploadProgress =
                  (index + currentFileProgress) / _selectedFiles.length;
            });
          },
        );

        mediaAttachments.add({'media_asset_id': assetId, 'alt_text': null});
      }

      if (!mounted) return;

      setState(() {
        _uploadStatus = 'در حال انتشار پست...';
        _uploadProgress = 1;
      });

      final post = await _postsRepository.createPublicPost(
        content: content,
        token: token,
        media: mediaAttachments,
      );

      if (!mounted) return;

      _contentController.clear();

      setState(() {
        _selectedFiles.clear();
        _selectedFileSizes.clear();
        _isSubmitting = false;
        _uploadStatus = null;
        _uploadProgress = 0;
      });

      widget.onPostCreated(post);
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _isSubmitting = false;
        _uploadStatus = null;
        _errorMessage = _friendlyErrorMessage(error);
      });
    }
  }

  String _friendlyErrorMessage(Object error) {
    final message = error.toString();

    if (message.contains('SocketException') ||
        message.contains('Connection refused')) {
      return 'ارتباط با سرور برقرار نشد. از روشن بودن بک‌اند مطمئن شو.';
    }

    return message;
  }

  String _extension(String filename) {
    final index = filename.lastIndexOf('.');

    if (index < 0 || index == filename.length - 1) {
      return '';
    }

    return filename.substring(index + 1).toLowerCase();
  }

  String _formatSize(int bytes) {
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(0)} کیلوبایت';
    }

    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} مگابایت';
    }

    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} گیگابایت';
  }

  void _showError(String message) {
    if (!mounted) return;

    setState(() => _errorMessage = message);
  }

  Widget _buildMediaPicker(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'عکس‌ها و ویدیوها',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Text(
              '${_selectedFiles.length} / $_maxMediaCount',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.s3),
        Text(
          'می‌توانی تا ۱۰ عکس یا ویدیو به نوشته اضافه کنی. '
          'رسانه‌ها بالای متن پست نمایش داده می‌شوند.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
            height: 1.8,
          ),
        ),
        const SizedBox(height: AppSpacing.s4),
        OutlinedButton.icon(
          onPressed:
              _isSubmitting ||
                  _isPickingFiles ||
                  _selectedFiles.length >= _maxMediaCount
              ? null
              : _pickMedia,
          icon: _isPickingFiles
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.add_photo_alternate_outlined),
          label: Text(
            _isPickingFiles ? 'در حال انتخاب...' : 'افزودن عکس یا ویدیو',
          ),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.s4),
            shape: RoundedRectangleBorder(borderRadius: AppRadius.r4All),
          ),
        ),
        if (_selectedFiles.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.s4),
          ...List.generate(
            _selectedFiles.length,
            (index) => _buildSelectedFile(
              context,
              _selectedFiles[index],
              _selectedFileSizes[index],
              index,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSelectedFile(
    BuildContext context,
    PlatformFile file,
    int fileSize,
    int index,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final extension = _extension(file.name);
    final isVideo = _videoExtensions.contains(extension);

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.s2),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s3,
        vertical: AppSpacing.s3,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: AppRadius.r4All,
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: isVideo
                  ? colors.tertiaryContainer
                  : colors.primaryContainer,
              borderRadius: AppRadius.r3All,
            ),
            child: Icon(
              isVideo ? Icons.videocam_rounded : Icons.image_rounded,
              color: isVideo
                  ? colors.onTertiaryContainer
                  : colors.onPrimaryContainer,
            ),
          ),
          const SizedBox(width: AppSpacing.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  file.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${isVideo ? 'ویدیو' : 'عکس'} · ${_formatSize(fileSize)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'حذف رسانه',
            onPressed: _isSubmitting ? null : () => _removeMedia(index),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }

  Widget _buildError(ColorScheme colors) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.s5),
      decoration: BoxDecoration(
        color: colors.errorContainer,
        borderRadius: AppRadius.r4All,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline_rounded, color: colors.onErrorContainer),
          const SizedBox(width: AppSpacing.s4),
          Expanded(
            child: Text(
              _errorMessage!,
              style: AppTypography.t9.copyWith(
                color: colors.onErrorContainer,
                height: 1.8,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUploadProgress(ThemeData theme, ColorScheme colors) {
    if (!_isSubmitting || _uploadStatus == null) {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.all(AppSpacing.s5),
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: 0.45),
        borderRadius: AppRadius.r4All,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _uploadStatus!,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.s3),
          LinearProgressIndicator(
            value: _uploadProgress.clamp(0.0, 1.0),
            minHeight: 6,
            borderRadius: BorderRadius.circular(10),
          ),
          const SizedBox(height: AppSpacing.s2),
          Text(
            '${(_uploadProgress * 100).round()}٪',
            textAlign: TextAlign.end,
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final content = _contentController.text.trim();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.s5,
          AppSpacing.s5,
          AppSpacing.s5,
          AppSpacing.s9,
        ),
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.s6),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [
                  colors.primaryContainer,
                  colors.surfaceContainerHighest,
                ],
              ),
              borderRadius: AppRadius.r6All,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: colors.surface.withValues(alpha: 0.8),
                    borderRadius: AppRadius.r4All,
                  ),
                  child: Icon(
                    Icons.edit_note_rounded,
                    color: colors.primary,
                    size: 28,
                  ),
                ),
                const SizedBox(width: AppSpacing.s4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'حرف دلت را بنویس',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.s3),
                      Text(
                        'گاهی نوشتن از احساسات و خاطره‌ها، راهی برای ارتباط و همراهی با دیگران است.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          height: 1.9,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.s7),
          Text(
            'متن نوشته',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: AppSpacing.s4),
          TextField(
            controller: _contentController,
            enabled: !_isSubmitting,
            autofocus: false,
            minLines: 7,
            maxLines: 14,
            maxLength: 10000,
            keyboardType: TextInputType.multiline,
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.start,
            onChanged: (_) {
              setState(() => _errorMessage = null);
            },
            decoration: InputDecoration(
              hintText:
                  'هر آنچه دوست داری با دیگران در میان بگذاری، اینجا بنویس...',
              hintMaxLines: 3,
              alignLabelWithHint: true,
              filled: true,
              fillColor: colors.surface,
              contentPadding: const EdgeInsets.all(AppSpacing.s6),
              border: OutlineInputBorder(borderRadius: AppRadius.r5All),
              enabledBorder: OutlineInputBorder(
                borderRadius: AppRadius.r5All,
                borderSide: BorderSide(color: colors.outlineVariant),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: AppRadius.r5All,
                borderSide: BorderSide(color: colors.primary, width: 1.5),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.s6),
          _buildMediaPicker(context, theme, colors),
          const SizedBox(height: AppSpacing.s5),
          Row(
            children: [
              Icon(Icons.public_rounded, size: 18, color: colors.primary),
              const SizedBox(width: AppSpacing.s3),
              Expanded(
                child: Text(
                  'این نوشته به‌صورت عمومی منتشر می‌شود.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          if (_errorMessage != null) ...[
            const SizedBox(height: AppSpacing.s5),
            _buildError(colors),
          ],
          const SizedBox(height: AppSpacing.s5),
          _buildUploadProgress(theme, colors),
          const SizedBox(height: AppSpacing.s7),
          SizedBox(
            height: 54,
            child: FilledButton.icon(
              onPressed: _isSubmitting || content.isEmpty ? null : _submitPost,
              icon: _isSubmitting
                  ? const SizedBox(
                      width: AppSpacing.s6,
                      height: AppSpacing.s6,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send_rounded),
              label: Text(
                _isSubmitting ? 'در حال انتشار...' : 'انتشار نوشته',
                style: AppTypography.t8.copyWith(fontWeight: FontWeight.w700),
              ),
              style: FilledButton.styleFrom(
                shape: RoundedRectangleBorder(borderRadius: AppRadius.r4All),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.s4),
          Text(
            'پیش از انتشار، مطمئن شو که متن نوشته اطلاعات خصوصی دیگران را افشا نمی‌کند.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.8,
            ),
          ),
        ],
      ),
    );
  }
}
