import 'package:flutter/material.dart';

import '../../../../core/design/design.dart';
import '../../../../core/network/access_token.dart';
import '../../../../core/ui/app_snackbar.dart';
import '../../../auth/data/auth_repository.dart';
import '../../../media/utils/media_asset_url.dart';
import '../../data/memorial_profiles_repository.dart';
import '../../models/memorial_profile.dart';
import '../../utils/jalali_date.dart';

class MemorialProfileDetailScreen extends StatefulWidget {
  const MemorialProfileDetailScreen({
    super.key,
    required this.profileId,
    required this.currentUserId,
    required this.authRepository,
  });

  final int profileId;
  final int currentUserId;
  final AuthRepository authRepository;

  @override
  State<MemorialProfileDetailScreen> createState() =>
      _MemorialProfileDetailScreenState();
}

class _MemorialProfileDetailScreenState
    extends State<MemorialProfileDetailScreen> {
  final MemorialProfilesRepository _repository = MemorialProfilesRepository();

  MemorialProfile? _profile;

  bool _isLoading = true;
  bool _isUpdatingMembership = false;

  String? _error;

  bool get _isCreator => _profile?.createdByUserId == widget.currentUserId;

  bool get _isFollowing => _profile?.isFollowing == true;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<String> _readToken() {
    return requireAccessToken(
      widget.authRepository.readAccessToken,
      message: 'نشست کاربری معتبر نیست. دوباره وارد شوید.',
    );
  }

  Future<void> _loadProfile() async {
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final token = await _readToken();

      final profile = await _repository.getProfile(
        profileId: widget.profileId,
        token: token,
      );

      if (!mounted) return;

      setState(() {
        _profile = profile;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _error = error.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _handleMembershipAction() async {
    if (_isUpdatingMembership || _isCreator) return;

    if (_isFollowing) {
      await _unfollow();
    } else {
      await _follow();
    }
  }

  Future<void> _follow() async {
    final relationship = await _chooseRelationship();

    if (relationship == null || !mounted) return;

    setState(() => _isUpdatingMembership = true);

    try {
      final token = await _readToken();

      await _repository.followProfile(
        profileId: widget.profileId,
        relationship: relationship,
        token: token,
      );

      await _loadProfile();

      if (mounted) {
        _showMessage('این عزیز آسمانی به فهرست شما اضافه شد.');
      }
    } catch (error) {
      if (mounted) {
        _showMessage('دنبال‌کردن انجام نشد: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _isUpdatingMembership = false);
      }
    }
  }

  Future<void> _unfollow() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('حذف از فهرست عزیزان من'),
        content: const Text(
          'آیا مطمئن هستید که می‌خواهید این پروفایل را از فهرست عزیزان خود حذف کنید؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('حذف از فهرست'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isUpdatingMembership = true);

    try {
      final token = await _readToken();

      await _repository.unfollowProfile(
        profileId: widget.profileId,
        token: token,
      );

      await _loadProfile();

      if (mounted) {
        _showMessage('پروفایل از فهرست شما حذف شد.');
      }
    } catch (error) {
      if (mounted) {
        _showMessage('حذف از فهرست انجام نشد: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _isUpdatingMembership = false);
      }
    }
  }

  Future<String?> _chooseRelationship() async {
    const relationships = <String, String>{
      'mother': 'مادرم',
      'father': 'پدرم',
      'sister': 'خواهرم',
      'brother': 'برادرم',
      'child': 'فرزندم',
      'spouse': 'همسرم',
      'friend': 'دوستم',
      'other': 'از نزدیکانم',
    };

    return showDialog<String>(
      context: context,
      builder: (dialogContext) {
        String selected = 'other';

        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('نسبت شما با این عزیز چیست؟'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  RadioGroup<String>(
                    groupValue: selected,
                    onChanged: (value) {
                      if (value == null) return;

                      setDialogState(() {
                        selected = value;
                      });
                    },
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: relationships.entries.map((entry) {
                        return RadioListTile<String>(
                          value: entry.key,
                          contentPadding: EdgeInsets.zero,
                          title: Text(entry.value),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('انصراف'),
                ),
                FilledButton(
                  onPressed: () {
                    Navigator.pop(dialogContext, selected);
                  },
                  child: const Text('تأیید'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  String _relationshipLabel(String? relationship) {
    return switch (relationship) {
      'mother' => 'مادر',
      'father' => 'پدر',
      'sister' => 'خواهر',
      'brother' => 'برادر',
      'child' => 'فرزند',
      'spouse' => 'همسر',
      'friend' => 'دوست',
      'other' => 'از نزدیکان',
      _ => 'مشخص نشده',
    };
  }

  void _showMessage(String message) {
    if (!mounted) return;

    AppSnackbar.show(context, message);
  }

  Widget _buildMemorialPhotoFallback(ColorScheme colors) {
    return ColoredBox(
      color: colors.primaryContainer,
      child: Icon(
        Icons.favorite_rounded,
        size: 58,
        color: colors.onPrimaryContainer,
      ),
    );
  }

  Widget _buildMemorialPhoto(MemorialProfile profile) {
    final colors = Theme.of(context).colorScheme;
    final imageUrl = MediaAssetUrl.thumbnail(profile.photoMediaAssetId);

    if (imageUrl == null) {
      return _buildMemorialPhotoFallback(colors);
    }

    return Image.network(
      imageUrl,
      width: 160,
      height: 160,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => _buildMemorialPhotoFallback(colors),
    );
  }

  Widget _buildInformationRow(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String value,
  }) {
    final colors = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: colors.primary),
          const SizedBox(width: AppSpacing.s4),
          SizedBox(
            width: 92,
            child: Text(
              title,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: colors.onSurfaceVariant),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w600, height: 1.7),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(MemorialProfile profile) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return RefreshIndicator(
      onRefresh: _loadProfile,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.s6,
          AppSpacing.s4,
          AppSpacing.s6,
          AppSpacing.s10,
        ),
        children: [
          Center(
            child: ClipRRect(
              borderRadius: AppRadius.r7All,
              child: SizedBox(
                width: 160,
                height: 160,
                child: _buildMemorialPhoto(profile),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.s6),
          Text(
            profile.fullName,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          if (profile.creatorDisplayName != null) ...[
            const SizedBox(height: AppSpacing.s3),
            Text(
              'ایجادشده توسط ${profile.creatorDisplayName}',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.s7),
          Card(
            elevation: 0,
            color: colors.surfaceContainerLow,
            shape: RoundedRectangleBorder(borderRadius: AppRadius.r5All),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.s5),
              child: Column(
                children: [
                  _buildInformationRow(
                    context,
                    icon: Icons.cake_outlined,
                    title: 'تاریخ تولد',
                    value: JalaliDate.display(profile.birthDate),
                  ),
                  Divider(color: colors.outlineVariant),
                  _buildInformationRow(
                    context,
                    icon: Icons.event_outlined,
                    title: 'تاریخ وفات',
                    value: JalaliDate.display(profile.deathDate),
                  ),
                  Divider(color: colors.outlineVariant),
                  _buildInformationRow(
                    context,
                    icon: Icons.people_outline_rounded,
                    title: 'همراهان',
                    value: '${profile.membersCount} نفر',
                  ),
                  if (profile.graveAddress != null) ...[
                    Divider(color: colors.outlineVariant),
                    _buildInformationRow(
                      context,
                      icon: Icons.location_on_outlined,
                      title: 'نشانی مزار',
                      value: profile.graveAddress!,
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (profile.memorialText != null &&
              profile.memorialText!.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.s6),
            Text(
              'یاد و خاطره',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: AppSpacing.s4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.s6),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: AppRadius.r5All,
              ),
              child: Text(
                profile.memorialText!,
                style: theme.textTheme.bodyMedium?.copyWith(height: 2),
              ),
            ),
          ],
          if (!_isCreator) ...[
            const SizedBox(height: AppSpacing.s7),
            SizedBox(
              height: 52,
              child: _isFollowing
                  ? OutlinedButton.icon(
                      onPressed: _isUpdatingMembership
                          ? null
                          : _handleMembershipAction,
                      icon: _isUpdatingMembership
                          ? const SizedBox(
                              width: AppSpacing.s6,
                              height: AppSpacing.s6,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.favorite_rounded),
                      label: const Text('حذف از عزیزان من'),
                    )
                  : FilledButton.icon(
                      onPressed: _isUpdatingMembership
                          ? null
                          : _handleMembershipAction,
                      icon: _isUpdatingMembership
                          ? const SizedBox(
                              width: AppSpacing.s6,
                              height: AppSpacing.s6,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.favorite_border_rounded),
                      label: const Text('افزودن به عزیزان من'),
                    ),
            ),
            if (_isFollowing && profile.relationship != null) ...[
              const SizedBox(height: AppSpacing.s3),
              Text(
                'نسبت شما: ${_relationshipLabel(profile.relationship)}',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('عزیز آسمانی')),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.s7),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.cloud_off_outlined, size: 44),
                      const SizedBox(height: AppSpacing.s4),
                      Text(_error!, textAlign: TextAlign.center),
                      const SizedBox(height: AppSpacing.s5),
                      FilledButton.icon(
                        onPressed: _loadProfile,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('تلاش دوباره'),
                      ),
                    ],
                  ),
                ),
              )
            : _profile == null
            ? const Center(child: Text('پروفایل پیدا نشد.'))
            : _buildContent(_profile!),
      ),
    );
  }
}
