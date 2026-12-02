import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../theme/app_theme.dart';

/// Reusable cross-platform (Web + Android) course video player with controls,
/// signed-URL refresh support, resume-position seeding, and progress tracking.
class CourseVideoPlayer extends StatefulWidget {
  final String? videoUrl;
  final String? fallbackImageUrl;
  final String? errorMessage;
  final Duration initialPosition;
  final ValueChanged<double>? onProgressRatio;
  final VoidCallback? onCompleted;
  final Future<void> Function()? onRefreshSource;

  const CourseVideoPlayer({
    super.key,
    required this.videoUrl,
    this.fallbackImageUrl,
    this.errorMessage,
    this.initialPosition = Duration.zero,
    this.onProgressRatio,
    this.onCompleted,
    this.onRefreshSource,
  });

  @override
  State<CourseVideoPlayer> createState() => _CourseVideoPlayerState();
}

class _CourseVideoPlayerState extends State<CourseVideoPlayer> {
  VideoPlayerController? _controller;
  bool _initializing = false;
  String? _playbackError;
  bool _muted = false;
  double _speed = 1.0;
  bool _completionReported = false;
  DateTime _lastProgressEmit = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    _initController();
  }

  @override
  void didUpdateWidget(covariant CourseVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoUrl != widget.videoUrl) {
      _completionReported = false;
      _initController();
    }
  }

  @override
  void dispose() {
    _disposeController();
    super.dispose();
  }

  void _disposeController() {
    final c = _controller;
    _controller = null;
    if (c != null) {
      c.removeListener(_onTick);
      unawaited(c.dispose());
    }
  }

  Future<void> _initController() async {
    _disposeController();
    final rawUrl = widget.videoUrl?.trim() ?? '';
    if (rawUrl.isEmpty) {
      setState(() {
        _initializing = false;
        _playbackError = widget.errorMessage ?? 'Video source is unavailable.';
      });
      return;
    }

    final uri = Uri.tryParse(rawUrl);
    if (uri == null || !uri.hasScheme || !uri.hasAuthority) {
      setState(() {
        _initializing = false;
        _playbackError = 'Invalid video URL.';
      });
      return;
    }

    setState(() {
      _initializing = true;
      _playbackError = null;
    });

    final controller = VideoPlayerController.networkUrl(uri);
    _controller = controller;
    controller.addListener(_onTick);

    try {
      await controller.initialize();
      if (!mounted || _controller != controller) return;
      if (widget.initialPosition > Duration.zero &&
          widget.initialPosition < controller.value.duration) {
        await controller.seekTo(widget.initialPosition);
      }
      await controller.setPlaybackSpeed(_speed);
      await controller.setVolume(_muted ? 0 : 1);
      if (mounted) {
        setState(() => _initializing = false);
      }
    } on Exception catch (e) {
      if (!mounted || _controller != controller) return;
      setState(() {
        _initializing = false;
        _playbackError =
            'Unable to load video (${e.toString().split('\n').first}). Check connection or refresh link.';
      });
    } on Error {
      if (!mounted || _controller != controller) return;
      setState(() {
        _initializing = false;
        _playbackError = 'Video playback is unavailable on this test device.';
      });
    }
  }

  void _onTick() {
    final c = _controller;
    if (c == null || !mounted) return;
    final val = c.value;
    if (val.hasError && _playbackError == null) {
      setState(() {
        _playbackError = val.errorDescription ??
            'Playback interrupted. The signed video link may have expired.';
      });
      return;
    }
    if (!val.isInitialized) return;
    final totalMs = val.duration.inMilliseconds;
    if (totalMs <= 0) return;

    final ratio = (val.position.inMilliseconds / totalMs).clamp(0.0, 1.0);
    final now = DateTime.now();
    if (now.difference(_lastProgressEmit).inSeconds >= 3) {
      _lastProgressEmit = now;
      widget.onProgressRatio?.call(ratio);
    }
    if (!_completionReported && ratio >= 0.85) {
      _completionReported = true;
      widget.onCompleted?.call();
    }
    setState(() {});
  }

  Future<void> _togglePlay() async {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    if (c.value.isPlaying) {
      await c.pause();
    } else {
      await c.play();
    }
  }

  Future<void> _toggleMute() async {
    final c = _controller;
    setState(() => _muted = !_muted);
    if (c != null && c.value.isInitialized) {
      await c.setVolume(_muted ? 0 : 1);
    }
  }

  Future<void> _cycleSpeed() async {
    const speeds = [1.0, 1.25, 1.5];
    final next = speeds[(speeds.indexOf(_speed) + 1) % speeds.length];
    setState(() => _speed = next);
    final c = _controller;
    if (c != null && c.value.isInitialized) {
      await c.setPlaybackSpeed(next);
    }
  }

  Future<void> _openFullscreen() async {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: SafeArea(
          child: Column(
            children: [
              Align(
                alignment: Alignment.topRight,
                child: IconButton(
                  tooltip: 'Exit fullscreen',
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.fullscreen_exit_rounded,
                      color: Colors.white, size: 28),
                ),
              ),
              Expanded(
                child: Center(
                  child: AspectRatio(
                    aspectRatio: c.value.aspectRatio > 0
                        ? c.value.aspectRatio
                        : 16 / 9,
                    child: VideoPlayer(c),
                  ),
                ),
              ),
              _buildControls(c, inFullscreen: true),
            ],
          ),
        ),
      ),
    );
  }

  static String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    final h = d.inHours;
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  Widget _buildControls(VideoPlayerController c, {bool inFullscreen = false}) {
    final val = c.value;
    final posMs = val.position.inMilliseconds.toDouble();
    final durMs =
        val.duration.inMilliseconds > 0 ? val.duration.inMilliseconds.toDouble() : 1.0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: .72),
        borderRadius: inFullscreen
            ? null
            : const BorderRadius.vertical(bottom: Radius.circular(16)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              trackHeight: 3,
              activeTrackColor: AppColors.softYellow,
              inactiveTrackColor: Colors.white24,
              thumbColor: AppColors.softYellow,
            ),
            child: Slider(
              min: 0,
              max: durMs,
              value: posMs.clamp(0, durMs),
              onChanged: (v) =>
                  c.seekTo(Duration(milliseconds: v.round())),
            ),
          ),
          Row(
            children: [
              IconButton(
                tooltip: val.isPlaying ? 'Pause' : 'Play',
                onPressed: _togglePlay,
                icon: Icon(
                  val.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: Colors.white,
                ),
              ),
              Text(
                '${_fmt(val.position)} / ${_fmt(val.duration)}',
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
              const Spacer(),
              TextButton(
                onPressed: _cycleSpeed,
                child: Text('${_speed}x',
                    style: const TextStyle(
                        color: AppColors.softYellow,
                        fontWeight: FontWeight.w700,
                        fontSize: 12)),
              ),
              IconButton(
                tooltip: _muted ? 'Unmute' : 'Mute',
                onPressed: _toggleMute,
                icon: Icon(
                  _muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              if (!inFullscreen)
                IconButton(
                  tooltip: 'Fullscreen',
                  onPressed: _openFullscreen,
                  icon: const Icon(Icons.fullscreen_rounded,
                      color: Colors.white, size: 22),
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    final initialized = c != null && c.value.isInitialized;
    final effectiveError = widget.errorMessage ?? _playbackError;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.deepBlue,
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: AspectRatio(
        aspectRatio:
            initialized && c.value.aspectRatio > 0 ? c.value.aspectRatio : 16 / 9,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (initialized)
              GestureDetector(
                onTap: _togglePlay,
                child: VideoPlayer(c),
              )
            else if (widget.fallbackImageUrl != null &&
                widget.fallbackImageUrl!.isNotEmpty)
              Positioned.fill(
                child: Opacity(
                  opacity: 0.35,
                  child: Image.network(
                    widget.fallbackImageUrl!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
            if (_initializing)
              const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: AppColors.softYellow),
                  SizedBox(height: 10),
                  Text('Loading lesson video…',
                      style: TextStyle(color: Colors.white, fontSize: 13)),
                ],
              )
            else if (effectiveError != null)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.videocam_off_rounded,
                        size: 38, color: AppColors.softYellow),
                    const SizedBox(height: 10),
                    Text(
                      effectiveError,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () async {
                        if (widget.onRefreshSource != null) {
                          await widget.onRefreshSource!();
                        }
                        await _initController();
                      },
                      icon: const Icon(Icons.refresh_rounded, size: 17),
                      label: const Text('Retry video'),
                    ),
                  ],
                ),
              )
            else if (initialized && !c.value.isPlaying)
              IconButton(
                onPressed: _togglePlay,
                icon: Container(
                  width: 64,
                  height: 64,
                  decoration: const BoxDecoration(
                    color: AppColors.softYellow,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.play_arrow_rounded,
                      size: 38, color: AppColors.deepBlue),
                ),
              ),
            if (initialized)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: _buildControls(c),
              ),
          ],
        ),
      ),
    );
  }
}
