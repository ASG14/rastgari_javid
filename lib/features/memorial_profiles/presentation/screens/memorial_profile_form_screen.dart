import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:shamsi_date/shamsi_date.dart';

import '../../../../core/design/design.dart';
import '../../../../core/ui/app_snackbar.dart';
import '../../../auth/data/auth_repository.dart';
import '../../../media/data/media_upload_repository.dart';
import '../../../media/utils/media_asset_url.dart';
import '../../data/memorial_profiles_repository.dart';
import '../../models/memorial_profile.dart';
import '../../utils/jalali_date.dart';

class MemorialProfileFormScreen extends StatefulWidget {
  const MemorialProfileFormScreen({
    super.key,
    required this.authRepository,
    this.profile,
  });

  final AuthRepository authRepository;
  final MemorialProfile? profile;

  @override
  State<MemorialProfileFormScreen> createState() =>
      _MemorialProfileFormScreenState();
}

class _MemorialProfileFormScreenState extends State<MemorialProfileFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _repository = MemorialProfilesRepository();
  final _mediaUploadRepository = MediaUploadRepository();

  late final TextEditingController _nameController;
  late final TextEditingController _memorialTextController;
  late final TextEditingController _graveAddressController;

  static const Map<String, String> _relationships = {
    'mother': 'مادرم',
    'father': 'پدرم',
    'sister': 'خواهرم',
    'brother': 'برادرم',
    'child': 'فرزندم',
    'spouse': 'همسرم',
    'friend': 'دوستم',
    'other': 'از نزدیکانم',
  };

  static const int _maxPhotoSize = 20 * 1024 * 1024;

  static const Set<String> _imageExtensions = {
    'jpg',
    'jpeg',
    'png',
    'webp',
    'gif',
    'avif',
    'bmp',
  };

  String? _relationship;
  String? _birthDate;
  String? _deathDate;

  PlatformFile? _selectedPhoto;
  Uint8List? _selectedPhotoBytes;

  int? _photoMediaAssetId;

  bool _shouldRemovePhoto = false;
  bool _isSaving = false;
  bool _isPickingPhoto = false;

  double _uploadProgress = 0;
  String? _uploadStatus;

  bool get _isEditing => widget.profile != null;

  @override
  void initState() {
    super.initState();

    final profile = widget.profile;

    _nameController = TextEditingController(text: profile?.fullName ?? '');

    _memorialTextController = TextEditingController(
      text: profile?.memorialText ?? '',
    );

    _graveAddressController = TextEditingController(
      text: profile?.graveAddress ?? '',
    );

    _relationship = profile?.relationship;
    _birthDate = JalaliDate.normalizeStoredDate(profile?.birthDate);
    _deathDate = JalaliDate.normalizeStoredDate(profile?.deathDate);
    _photoMediaAssetId = profile?.photoMediaAssetId;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _memorialTextController.dispose();
    _graveAddressController.dispose();
    _mediaUploadRepository.close();
    super.dispose();
  }

  Future<String?> _selectJalaliDate({
    required String title,
    String? initialValue,
  }) async {
    final now = Jalali.now();
    final initial = JalaliDate.parse(initialValue) ?? now;

    int selectedYear = initial.year;
    int selectedMonth = initial.month;
    int selectedDay = initial.day;

    const firstYear = 1200;
    final lastYear = now.year;

    if (selectedYear < firstYear || selectedYear > lastYear) {
      selectedYear = now.year;
      selectedMonth = now.month;
      selectedDay = now.day;
    }

    return showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final monthLength = JalaliDate.daysInMonth(
              selectedYear,
              selectedMonth,
            );

            if (selectedDay > monthLength) {
              selectedDay = monthLength;
            }

            final isCurrentYear = selectedYear == now.year;
            final maximumMonth = isCurrentYear ? now.month : 12;

            if (selectedMonth > maximumMonth) {
              selectedMonth = maximumMonth;
            }

            final maximumDay =
                selectedYear == now.year && selectedMonth == now.month
                ? now.day
                : monthLength;

            if (selectedDay > maximumDay) {
              selectedDay = maximumDay;
            }

            return Directionality(
              textDirection: TextDirection.rtl,
              child: AlertDialog(
                title: Text(title),
                content: SizedBox(
                  width: 360,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'تاریخ موردنظر را بر اساس تقویم شمسی انتخاب کنید.',
                      ),
                      const SizedBox(height: AppSpacing.s6),
                      Row(
                        children: [
                          Expanded(
                            flex: 4,
                            child: DropdownButtonFormField<int>(
                              initialValue: selectedYear,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'سال',
                                border: OutlineInputBorder(),
                              ),
                              items: [
                                for (
                                  int year = lastYear;
                                  year >= firstYear;
                                  year--
                                )
                                  DropdownMenuItem(
                                    value: year,
                                    child: Text(
                                      JalaliDate.toPersianDigits(
                                        year.toString(),
                                      ),
                                    ),
                                  ),
                              ],
                              onChanged: (value) {
                                if (value == null) return;

                                setDialogState(() {
                                  selectedYear = value;

                                  final newMonthLength = JalaliDate.daysInMonth(
                                    selectedYear,
                                    selectedMonth,
                                  );

                                  if (selectedDay > newMonthLength) {
                                    selectedDay = newMonthLength;
                                  }

                                  if (selectedYear == now.year &&
                                      selectedMonth > now.month) {
                                    selectedMonth = now.month;
                                  }
                                });
                              },
                            ),
                          ),
                          const SizedBox(width: AppSpacing.s3),
                          Expanded(
                            flex: 5,
                            child: DropdownButtonFormField<int>(
                              initialValue: selectedMonth,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'ماه',
                                border: OutlineInputBorder(),
                              ),
                              items: [
                                for (
                                  int month = 1;
                                  month <= maximumMonth;
                                  month++
                                )
                                  DropdownMenuItem(
                                    value: month,
                                    child: Text(
                                      JalaliDate.monthNames[month - 1],
                                    ),
                                  ),
                              ],
                              onChanged: (value) {
                                if (value == null) return;

                                setDialogState(() {
                                  selectedMonth = value;

                                  final newLength = JalaliDate.daysInMonth(
                                    selectedYear,
                                    selectedMonth,
                                  );

                                  if (selectedDay > newLength) {
                                    selectedDay = newLength;
                                  }

                                  final newMaximumDay =
                                      selectedYear == now.year &&
                                          selectedMonth == now.month
                                      ? now.day
                                      : newLength;

                                  if (selectedDay > newMaximumDay) {
                                    selectedDay = newMaximumDay;
                                  }
                                });
                              },
                            ),
                          ),
                          const SizedBox(width: AppSpacing.s3),
                          Expanded(
                            flex: 3,
                            child: DropdownButtonFormField<int>(
                              initialValue: selectedDay,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'روز',
                                border: OutlineInputBorder(),
                              ),
                              items: [
                                for (int day = 1; day <= maximumDay; day++)
                                  DropdownMenuItem(
                                    value: day,
                                    child: Text(
                                      JalaliDate.toPersianDigits(
                                        day.toString(),
                                      ),
                                    ),
                                  ),
                              ],
                              onChanged: (value) {
                                if (value == null) return;

                                setDialogState(() {
                                  selectedDay = value;
                                });
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.s5),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(AppSpacing.s4),
                        decoration: BoxDecoration(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerLow,
                          borderRadius: AppRadius.r3All,
                        ),
                        child: Text(
                          '${JalaliDate.toPersianDigits(selectedDay.toString())} '
                          '${JalaliDate.monthNames[selectedMonth - 1]} '
                          '${JalaliDate.toPersianDigits(selectedYear.toString())}',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: const Text('انصراف'),
                  ),
                  FilledButton(
                    onPressed: () {
                      final result = JalaliDate.format(
                        selectedYear,
                        selectedMonth,
                        selectedDay,
                      );

                      Navigator.of(dialogContext).pop(result);
                    },
                    child: const Text('تأیید تاریخ'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _selectDate({required bool isBirthDate}) async {
    final currentValue = isBirthDate ? _birthDate : _deathDate;

    final selected = await _selectJalaliDate(
      title: isBirthDate ? 'انتخاب تاریخ تولد' : 'انتخاب تاریخ وفات',
      initialValue: currentValue,
    );

    if (selected == null || !mounted) return;

    setState(() {
      if (isBirthDate) {
        _birthDate = selected;
      } else {
        _deathDate = selected;
      }
    });
  }

  void _clearDate({required bool isBirthDate}) {
    setState(() {
      if (isBirthDate) {
        _birthDate = null;
      } else {
        _deathDate = null;
      }
    });
  }

  Future<void> _pickPhoto() async {
    if (_isSaving || _isPickingPhoto) return;

    setState(() {
      _isPickingPhoto = true;
    });

    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: _imageExtensions.toList(),
      );

      if (!mounted || file == null) return;

      final extension = file.name.split('.').last.toLowerCase();

      if (!_imageExtensions.contains(extension)) {
        _showMessage('فرمت تصویر پشتیبانی نمی‌شود.');
        return;
      }

      final fileSize = file.lengthSync() ?? await file.length();

      if (fileSize == null || fileSize <= 0 || fileSize > _maxPhotoSize) {
        _showMessage('حجم تصویر باید بیشتر از صفر و حداکثر ۲۰ مگابایت باشد.');
        return;
      }

      final imageBytes = await file.readAsBytes();

      if (!mounted) return;

      if (imageBytes.isEmpty) {
        _showMessage('خواندن تصویر انتخاب‌شده امکان‌پذیر نیست.');
        return;
      }

      setState(() {
        _selectedPhoto = file;
        _selectedPhotoBytes = imageBytes;
        _shouldRemovePhoto = false;
      });
    } catch (error) {
      if (mounted) {
        _showMessage('انتخاب تصویر ناموفق بود: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _isPickingPhoto = false);
      }
    }
  }

  void _removePhoto() {
    if (_isSaving) return;

    setState(() {
      _selectedPhoto = null;
      _selectedPhotoBytes = null;
      _photoMediaAssetId = null;
      _shouldRemovePhoto = true;
    });
  }

  String? _validateName(String? value) {
    final name = value?.trim() ?? '';

    if (name.isEmpty) {
      return 'نام و نام خانوادگی را وارد کنید.';
    }

    if (name.length > 150) {
      return 'نام نمی‌تواند بیشتر از ۱۵۰ کاراکتر باشد.';
    }

    return null;
  }

  String? _validateMemorialText(String? value) {
    if ((value?.length ?? 0) > 10000) {
      return 'دل‌نوشته نمی‌تواند بیشتر از ۱۰۰۰۰ کاراکتر باشد.';
    }

    return null;
  }

  String? _validateGraveAddress(String? value) {
    if ((value?.length ?? 0) > 500) {
      return 'نشانی مزار نمی‌تواند بیشتر از ۵۰۰ کاراکتر باشد.';
    }

    return null;
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) return;

    if (!_isEditing && _relationship == null) {
      _showMessage('نسبت خود با مرحوم را مشخص کنید.');
      return;
    }

    if (_birthDate != null && !JalaliDate.isValid(_birthDate)) {
      _showMessage('تاریخ تولد معتبر نیست.');
      return;
    }

    if (_deathDate != null && !JalaliDate.isValid(_deathDate)) {
      _showMessage('تاریخ وفات معتبر نیست.');
      return;
    }

    if (_birthDate != null &&
        _deathDate != null &&
        JalaliDate.isAfter(_birthDate!, _deathDate!)) {
      _showMessage('تاریخ وفات نمی‌تواند قبل از تاریخ تولد باشد.');
      return;
    }

    setState(() {
      _isSaving = true;
      _uploadProgress = 0;
      _uploadStatus = null;
    });

    try {
      final token = await widget.authRepository.readAccessToken();

      if (token == null || token.isEmpty) {
        throw Exception('نشست کاربری معتبر نیست. دوباره وارد شوید.');
      }

      final fullName = _nameController.text.trim();
      final memorialText = _memorialTextController.text.trim();
      final graveAddress = _graveAddressController.text.trim();

      int? photoId = _shouldRemovePhoto
          ? null
          : widget.profile?.photoMediaAssetId;

      if (_selectedPhoto != null) {
        setState(() {
          _uploadStatus = 'در حال بارگذاری و پردازش تصویر...';
          _uploadProgress = 0;
        });

        photoId = await _mediaUploadRepository.uploadFile(
          file: _selectedPhoto!,
          token: token,
          onProgress: (uploaded, total) {
            if (!mounted) return;

            setState(() {
              _uploadProgress = total <= 0
                  ? 0
                  : (uploaded / total).clamp(0.0, 1.0);
            });
          },
        );
      }

      if (!mounted) return;

      setState(() {
        _uploadStatus = 'در حال ذخیره اطلاعات پروفایل...';
      });

      if (_isEditing) {
        await _repository.updateProfile(
          profileId: widget.profile!.id,
          fullName: fullName,
          token: token,
          birthDate: _birthDate,
          deathDate: _deathDate,
          memorialText: memorialText,
          graveAddress: graveAddress,
          photoMediaAssetId: photoId,
        );
      } else {
        await _repository.createProfile(
          fullName: fullName,
          relationship: _relationship!,
          token: token,
          birthDate: _birthDate,
          deathDate: _deathDate,
          memorialText: memorialText,
          graveAddress: graveAddress,
          photoMediaAssetId: photoId,
        );
      }

      if (!mounted) return;

      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;

      _showMessage('ذخیره اطلاعات انجام نشد: $error');
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _uploadStatus = null;
        });
      }
    }
  }

  void _showMessage(String message) {
    AppSnackbar.show(context, message);
  }

  Widget _buildSectionTitle(
    BuildContext context,
    String title, {
    String? description,
  }) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        if (description != null) ...[
          const SizedBox(height: AppSpacing.s2),
          Text(
            description,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.7,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildDateField({
    required String title,
    required String description,
    required String? value,
    required VoidCallback onTap,
    required VoidCallback onClear,
  }) {
    final colors = Theme.of(context).colorScheme;
    final hasValue = value != null && value.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: AppSpacing.s3),
        InkWell(
          onTap: _isSaving ? null : onTap,
          borderRadius: AppRadius.r4All,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.s5,
              vertical: AppSpacing.s5,
            ),
            decoration: BoxDecoration(
              border: Border.all(color: colors.outlineVariant),
              borderRadius: AppRadius.r4All,
            ),
            child: Row(
              children: [
                Icon(
                  Icons.calendar_month_rounded,
                  color: colors.primary,
                  size: 21,
                ),
                const SizedBox(width: AppSpacing.s4),
                Expanded(
                  child: Text(
                    hasValue ? JalaliDate.display(value) : 'انتخاب تاریخ شمسی',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: hasValue
                          ? colors.onSurface
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ),
                if (hasValue)
                  IconButton(
                    tooltip: 'پاک کردن تاریخ',
                    onPressed: _isSaving ? null : onClear,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded, size: 19),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.s2),
        Text(
          description,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: colors.onSurfaceVariant),
        ),
      ],
    );
  }

  Widget _photoPlaceholder(ColorScheme colors) {
    return ColoredBox(
      color: colors.primaryContainer,
      child: Icon(
        Icons.favorite_rounded,
        size: 46,
        color: colors.onPrimaryContainer,
      ),
    );
  }

  Widget _buildPhotoPicker() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final selectedBytes = _selectedPhotoBytes;

    final currentPhotoUrl = _selectedPhoto == null && !_shouldRemovePhoto
        ? MediaAssetUrl.thumbnail(_photoMediaAssetId)
        : null;

    Widget photo;

    if (selectedBytes != null) {
      photo = Image.memory(
        selectedBytes,
        width: 112,
        height: 112,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _photoPlaceholder(colors),
      );
    } else if (currentPhotoUrl != null) {
      photo = Image.network(
        currentPhotoUrl,
        width: 112,
        height: 112,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _photoPlaceholder(colors),
      );
    } else {
      photo = _photoPlaceholder(colors);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle(
          context,
          'تصویر عزیز آسمانی',
          description: 'تصویر مناسب و محترمانه‌ای برای یادبود انتخاب کنید.',
        ),
        const SizedBox(height: AppSpacing.s4),
        Center(
          child: Column(
            children: [
              ClipRRect(
                borderRadius: AppRadius.r5All,
                child: SizedBox(width: 112, height: 112, child: photo),
              ),
              const SizedBox(height: AppSpacing.s4),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: AppSpacing.s3,
                children: [
                  OutlinedButton.icon(
                    onPressed: _isSaving || _isPickingPhoto ? null : _pickPhoto,
                    icon: _isPickingPhoto
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.add_photo_alternate_outlined),
                    label: Text(
                      _isPickingPhoto ? 'در حال انتخاب...' : 'انتخاب تصویر',
                    ),
                  ),
                  if (_selectedPhoto != null ||
                      (_photoMediaAssetId != null && !_shouldRemovePhoto))
                    TextButton.icon(
                      onPressed: _isSaving ? null : _removePhoto,
                      icon: const Icon(Icons.delete_outline_rounded),
                      label: const Text('حذف تصویر'),
                    ),
                ],
              ),
              if (_selectedPhoto != null) ...[
                const SizedBox(height: AppSpacing.s2),
                Text(
                  _selectedPhoto!.name,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isEditing ? 'ویرایش پروفایل یادبود' : 'ثبت عزیز آسمانی'),
        ),
        body: SafeArea(
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.s6,
                AppSpacing.s4,
                AppSpacing.s6,
                AppSpacing.s8,
              ),
              children: [
                Container(
                  padding: const EdgeInsets.all(AppSpacing.s5),
                  decoration: BoxDecoration(
                    color: colors.primaryContainer.withValues(alpha: 0.45),
                    borderRadius: AppRadius.r5All,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.favorite_rounded,
                        color: colors.primary,
                        size: 27,
                      ),
                      const SizedBox(width: AppSpacing.s4),
                      Expanded(
                        child: Text(
                          'این صفحه برای ثبت یاد و خاطره عزیزانی است که از میان ما رفته‌اند. اطلاعات را با دقت و احترام وارد کنید.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            height: 1.8,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.s8),
                _buildSectionTitle(
                  context,
                  'اطلاعات اصلی',
                  description: 'نام و مشخصات اولیه پروفایل یادبود',
                ),
                const SizedBox(height: AppSpacing.s5),
                TextFormField(
                  controller: _nameController,
                  enabled: !_isSaving,
                  maxLength: 150,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'نام و نام خانوادگی',
                    hintText: 'نام عزیز آسمانی',
                    prefixIcon: Icon(Icons.person_outline_rounded),
                    border: OutlineInputBorder(),
                  ),
                  validator: _validateName,
                ),
                if (!_isEditing) ...[
                  const SizedBox(height: AppSpacing.s5),
                  DropdownButtonFormField<String>(
                    initialValue: _relationship,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'نسبت شما با مرحوم',
                      prefixIcon: Icon(Icons.people_outline_rounded),
                      border: OutlineInputBorder(),
                    ),
                    items: _relationships.entries.map((entry) {
                      return DropdownMenuItem<String>(
                        value: entry.key,
                        child: Text(entry.value),
                      );
                    }).toList(),
                    onChanged: _isSaving
                        ? null
                        : (value) {
                            setState(() => _relationship = value);
                          },
                  ),
                ],
                const SizedBox(height: AppSpacing.s8),
                _buildPhotoPicker(),
                const SizedBox(height: AppSpacing.s8),
                _buildSectionTitle(
                  context,
                  'تاریخ‌های مهم',
                  description: 'تاریخ‌ها را بر اساس تقویم شمسی وارد کنید. ثبت آن‌ها اختیاری است.',
                ),
                const SizedBox(height: AppSpacing.s5),
                _buildDateField(
                  title: 'تاریخ تولد',
                  description: 'تاریخ تولد عزیز آسمانی',
                  value: _birthDate,
                  onTap: () => _selectDate(isBirthDate: true),
                  onClear: () => _clearDate(isBirthDate: true),
                ),
                const SizedBox(height: AppSpacing.s6),
                _buildDateField(
                  title: 'تاریخ وفات',
                  description: 'تاریخ درگذشت عزیز آسمانی',
                  value: _deathDate,
                  onTap: () => _selectDate(isBirthDate: false),
                  onClear: () => _clearDate(isBirthDate: false),
                ),
                const SizedBox(height: AppSpacing.s8),
                _buildSectionTitle(
                  context,
                  'یاد و خاطره',
                  description: 'اطلاعات تکمیلی برای آشنایی و گرامی‌داشت یاد او',
                ),
                const SizedBox(height: AppSpacing.s5),
                TextFormField(
                  controller: _memorialTextController,
                  enabled: !_isSaving,
                  minLines: 4,
                  maxLines: 8,
                  maxLength: 10000,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'دل‌نوشته و متن یادبود',
                    hintText: 'از خاطرات، ویژگی‌ها و یادگارهای او بنویسید...',
                    alignLabelWithHint: true,
                    border: OutlineInputBorder(),
                  ),
                  validator: _validateMemorialText,
                ),
                const SizedBox(height: AppSpacing.s5),
                TextFormField(
                  controller: _graveAddressController,
                  enabled: !_isSaving,
                  maxLength: 500,
                  minLines: 2,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'نشانی مزار',
                    hintText: 'نشانی آرامستان و محل دفن',
                    prefixIcon: Icon(Icons.location_on_outlined),
                    alignLabelWithHint: true,
                    border: OutlineInputBorder(),
                  ),
                  validator: _validateGraveAddress,
                ),
                if (_uploadStatus != null) ...[
                  const SizedBox(height: AppSpacing.s4),
                  Text(_uploadStatus!, style: theme.textTheme.bodySmall),
                  const SizedBox(height: AppSpacing.s2),
                  LinearProgressIndicator(
                    value: _selectedPhoto == null
                        ? null
                        : _uploadProgress.clamp(0.0, 1.0),
                  ),
                ],
                const SizedBox(height: AppSpacing.s8),
                SizedBox(
                  height: 52,
                  child: FilledButton.icon(
                    onPressed: _isSaving ? null : _save,
                    icon: _isSaving
                        ? const SizedBox(
                            width: AppSpacing.s6,
                            height: AppSpacing.s6,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check_rounded),
                    label: Text(
                      _isSaving
                          ? 'در حال ذخیره اطلاعات...'
                          : _isEditing
                          ? 'ذخیره تغییرات'
                          : 'ثبت پروفایل یادبود',
                    ),
                    style: FilledButton.styleFrom(shape: const StadiumBorder()),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
