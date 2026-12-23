import 'dart:async';

import 'package:hacki/config/constants.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/styles/styles.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

class GalleryVideo extends StatefulWidget {
  const GalleryVideo({super.key});

  @override
  State<GalleryVideo> createState() => _GalleryVideoState();
}

class _GalleryVideoState extends State<GalleryVideo> {
  VideoPlayerController? _controller;
  bool _failed = false;

  @override
  void dispose() {
    unawaited(_controller?.dispose());
    super.dispose();
  }

  Future<void> _togglePlayback() async {
    final VideoPlayerController? current = _controller;
    try {
      if (current == null || current.value.hasError) {
        unawaited(current?.dispose());
        final VideoPlayerController player = VideoPlayerController.asset(
          Constants.galleryVideo,
        );
        setState(() {
          _controller = player;
          _failed = false;
        });
        await player.initialize();
        if (mounted && player == _controller) await player.play();
      } else if (current.value.isPlaying) {
        await current.pause();
      } else if (current.value.isInitialized) {
        await current.play();
      }
    } on Exception {
      if (!mounted) return;
      unawaited(_controller?.dispose());
      setState(() {
        _controller = null;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final VideoPlayerController? controller = _controller;
    if (controller == null) return _buildVideo(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (BuildContext context, _) => _buildVideo(context),
    );
  }

  Widget _buildVideo(BuildContext context) {
    final VideoPlayerController? controller = _controller;
    final bool failed = _failed || (controller?.value.hasError ?? false);
    final bool ready =
        !failed && controller != null && controller.value.isInitialized;
    final bool loading = !failed && controller != null && !ready;
    final bool playing = ready && controller.value.isPlaying;
    final (IconData icon, String label) = switch ((failed, playing)) {
      (true, _) => (Icons.refresh, 'Retry'.i18n),
      (_, true) => (Icons.pause_rounded, 'Pause video'.i18n),
      _ => (
        Icons.play_arrow_rounded,
        'Play video of Taro beside a laptop'.i18n,
      ),
    };

    return AspectRatio(
      aspectRatio: ready ? controller.value.aspectRatio : 16 / 9,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          if (ready)
            VideoPlayer(controller)
          else
            Image.asset(
              Constants.galleryVideoPreview,
              excludeFromSemantics: true,
            ),
          Semantics(
            button: true,
            label: label,
            child: InkWell(
              onTap: loading ? null : _togglePlayback,
              child: Align(
                alignment: Alignment.bottomLeft,
                child: Padding(
                  padding: const EdgeInsets.all(Dimens.pt12),
                  child: CircleAvatar(
                    backgroundColor: Colors.black54,
                    foregroundColor: Palette.white,
                    child: loading
                        ? const SizedBox.square(
                            dimension: Dimens.pt20,
                            child: CircularProgressIndicator(
                              color: Palette.white,
                              strokeWidth: Dimens.pt2,
                            ),
                          )
                        : Icon(icon, size: Dimens.pt30),
                  ),
                ),
              ),
            ),
          ),
          if (ready)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: VideoProgressIndicator(
                controller,
                allowScrubbing: true,
                colors: VideoProgressColors(
                  playedColor: Theme.of(context).colorScheme.primary,
                  bufferedColor: Colors.white54,
                ),
                padding: const EdgeInsets.only(top: Dimens.pt10),
              ),
            ),
        ],
      ),
    );
  }
}
