import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../../core/config/api_config.dart';
import '../../../auth/data/auth_repository.dart';
import '../../models/post_media.dart';

class PostMediaCarousel extends StatefulWidget {
  const PostMediaCarousel({
    super.key,
    required this.media,
    required this.authRepository,
    this.legacyMediaUrl,
  });

  final List<PostMedia> media;
  final AuthRepository authRepository;
  final String? legacyMediaUrl;

  @override
  State<PostMediaCarousel> createState() => _PostMediaCarouselState();
}

class _PostMediaCarouselState extends State<PostMediaCarousel> {
  late final PageController _pageController;
  late Future<String?> _tokenFuture;

  int _currentPage = 0;

  List<_CarouselMedia> get _items {
    if (widget.media.isNotEmpty) {
      return widget.media
          .map(
            (item) => _CarouselMedia(
              url: item.displayUrl,
              mediaType: item.mediaType,
              mimeType: item.mimeType,
            ),
          )
          .toList();
    }

    final legacyUrl = widget.legacyMediaUrl;

    if (legacyUrl != null && legacyUrl.trim().isNotEmpty) {
      return [
        _CarouselMedia(
          url: legacyUrl,
          mediaType: 'image',
          mimeType: 'image/jpeg',
        ),
      ];
    }

    return const [];
  }

  @override
  void initState() {
    super.initState();

    _pageController = PageController();
    _tokenFuture = widget.authRepository.readAccessToken();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  String _resolveUrl(String path) {
    final uri = Uri.tryParse(path);

    if (uri != null && uri.hasScheme) {
      return path;
    }

    return Uri.parse(ApiConfig.baseUrl).resolve(path).toString();
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;

    if (items.isEmpty) {
      return const SizedBox.shrink();
    }

    final colors = Theme.of(context).colorScheme;

    return FutureBuilder<String?>(
      future: _tokenFuture,
      builder: (context, snapshot) {
        final token = snapshot.data;

        final headers = token == null || token.isEmpty
            ? const <String, String>{}
            : <String, String>{'Authorization': 'Bearer $token'};

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AspectRatio(
              aspectRatio: 4 / 3,
              child: PageView.builder(
                controller: _pageController,
                itemCount: items.length,
                onPageChanged: (index) {
                  setState(() => _currentPage = index);
                },
                itemBuilder: (context, index) {
                  final item = items[index];

                  return _MediaSlide(
                    key: ValueKey('${item.url}-$index'),
                    url: _resolveUrl(item.url),
                    mediaType: item.mediaType,
                    mimeType: item.mimeType,
                    headers: headers,
                  );
                },
              ),
            ),
            if (items.length > 1)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '${_currentPage + 1} / ${items.length}',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 12),
                    ...List.generate(
                      items.length,
                      (index) => AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: index == _currentPage ? 18 : 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: index == _currentPage
                              ? colors.primary
                              : colors.outlineVariant,
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _CarouselMedia {
  const _CarouselMedia({
    required this.url,
    required this.mediaType,
    required this.mimeType,
  });

  final String url;
  final String mediaType;
  final String mimeType;
}

class _MediaSlide extends StatelessWidget {
  const _MediaSlide({
    super.key,
    required this.url,
    required this.mediaType,
    required this.mimeType,
    required this.headers,
  });

  final String url;
  final String mediaType;
  final String mimeType;
  final Map<String, String> headers;

  @override
  Widget build(BuildContext context) {
    if (mediaType == 'image' || mimeType.startsWith('image/')) {
      return Image.network(
        url,
        headers: headers,
        fit: BoxFit.cover,
        width: double.infinity,
        errorBuilder: (context, error, stackTrace) {
          return const _MediaError();
        },
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;

          return const _MediaLoading();
        },
      );
    }

    if (mediaType == 'video' || mimeType.startsWith('video/')) {
      return _VideoSlide(url: url, headers: headers);
    }

    return const _UnsupportedMedia();
  }
}

class _VideoSlide extends StatefulWidget {
  const _VideoSlide({required this.url, required this.headers});

  final String url;
  final Map<String, String> headers;

  @override
  State<_VideoSlide> createState() => _VideoSlideState();
}

class _VideoSlideState extends State<_VideoSlide> {
  late final VideoPlayerController _controller;

  bool _initializationFailed = false;

  @override
  void initState() {
    super.initState();

    _controller = VideoPlayerController.networkUrl(
      Uri.parse(widget.url),
      httpHeaders: widget.headers,
    );

    _initialize();
  }

  Future<void> _initialize() async {
    try {
      await _controller.initialize();
      await _controller.setLooping(false);

      if (mounted) {
        setState(() {});
      }
    } catch (_) {
      if (mounted) {
        setState(() => _initializationFailed = true);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _togglePlayback() async {
    if (!_controller.value.isInitialized) return;

    if (_controller.value.isPlaying) {
      await _controller.pause();
    } else {
      await _controller.play();
    }

    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_initializationFailed) {
      return const _MediaError();
    }

    if (!_controller.value.isInitialized) {
      return const _MediaLoading();
    }

    final colors = Theme.of(context).colorScheme;
    final aspectRatio = _controller.value.aspectRatio > 0
        ? _controller.value.aspectRatio
        : 16 / 9;

    return ColoredBox(
      color: Colors.black,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Center(
            child: AspectRatio(
              aspectRatio: aspectRatio,
              child: VideoPlayer(_controller),
            ),
          ),
          Positioned(
            bottom: 14,
            right: 14,
            child: IconButton.filled(
              onPressed: _togglePlayback,
              style: IconButton.styleFrom(
                backgroundColor: Colors.black.withValues(alpha: 0.65),
                foregroundColor: Colors.white,
              ),
              icon: Icon(
                _controller.value.isPlaying
                    ? Icons.pause_rounded
                    : Icons.play_arrow_rounded,
                size: 30,
              ),
            ),
          ),
          Positioned(
            bottom: 14,
            left: 14,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.videocam_rounded,
                    size: 15,
                    color: Colors.white,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    _formatDuration(_controller.value.duration),
                    style: const TextStyle(color: Colors.white, fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
          if (_controller.value.isBuffering)
            const Center(child: CircularProgressIndicator(color: Colors.white)),
          if (!_controller.value.isPlaying)
            IgnorePointer(
              child: Icon(
                Icons.play_circle_fill_rounded,
                size: 64,
                color: colors.onPrimary.withValues(alpha: 0.9),
              ),
            ),
        ],
      ),
    );
  }

  String _formatDuration(Duration duration) {
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');

    return '$minutes:$seconds';
  }
}

class _MediaLoading extends StatelessWidget {
  const _MediaLoading();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: const Center(child: CircularProgressIndicator()),
    );
  }
}

class _MediaError extends StatelessWidget {
  const _MediaError();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: const Center(child: Icon(Icons.broken_image_outlined, size: 42)),
    );
  }
}

class _UnsupportedMedia extends StatelessWidget {
  const _UnsupportedMedia();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: const Center(
        child: Icon(Icons.insert_drive_file_outlined, size: 42),
      ),
    );
  }
}
