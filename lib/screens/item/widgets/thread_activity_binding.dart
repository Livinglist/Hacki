import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/services/services.dart';

class ThreadActivityBinding extends StatefulWidget {
  const ThreadActivityBinding({super.key});

  @override
  State<ThreadActivityBinding> createState() => _ThreadActivityBindingState();
}

class _ThreadActivityBindingState extends State<ThreadActivityBinding> {
  final ThreadActivityService _service = ThreadActivityService();
  late final AppLifecycleListener _lifecycle;
  bool _wasPaused = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onPause: () => _wasPaused = true,
      onResume: () {
        if (!_wasPaused) return;
        _wasPaused = false;
        final CommentsCubit cubit = context.read<CommentsCubit>();
        if (_story(cubit.state) != null) {
          unawaited(cubit.refresh(onError: null, preservePosition: true));
        }
      },
    );
  }

  Story? _story(CommentsState state) {
    final Item item = state.item;
    if (state.isOfflineReading ||
        state.onlyShowTargetComment ||
        item is! Story ||
        item.id <= 0 ||
        item.hidden ||
        !(item.isStory || item.isPoll)) {
      return null;
    }
    return item;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update(context.read<CommentsCubit>().state);
  }

  void _update(CommentsState state) {
    final Story? story = _story(state);
    if (story == null) {
      unawaited(_service.clear());
      return;
    }
    unawaited(
      _service.show(
        story: story,
        comments: state.comments,
        blocked: context.read<BlocklistCubit>().state.blocklist,
        keywords: context.read<FilterCubit>().state.keywords,
        proxy: context.read<NetworkProxyCubit>().state.proxy,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<CommentsCubit, CommentsState>(
      listenWhen: (CommentsState previous, CommentsState current) =>
          previous.item != current.item ||
          previous.onlyShowTargetComment != current.onlyShowTargetComment ||
          (previous.status != current.status &&
              current.status == CommentsStatus.allLoaded),
      listener: (_, CommentsState state) => _update(state),
      child: const SizedBox.shrink(),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    unawaited(_service.clear());
    super.dispose();
  }
}
