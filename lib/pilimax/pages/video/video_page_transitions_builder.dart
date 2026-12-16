import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:PiliMax/pilimax/common/widgets/video_card/video_transition_registry.dart';
import 'package:PiliMax/pilimax/pages/video/video_detail_back_progress.dart';
import 'package:PiliMax/pilimax/pages/video/video_detail_entry_overlay.dart';
import 'package:PiliMax/pilimax/pages/video/video_detail_session.dart';
import 'package:PiliMax/pilimax/pages/video/video_detail_transition_timing.dart';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/services.dart';

/// Keeps the stock Android transition everywhere except the video route.
///
/// The video route still forwards Android predictive-back events into its
/// PageRoute, but owns the visual transform so it is not animated twice.
class AppPredictiveBackPageTransitionsBuilder extends PageTransitionsBuilder {
  const AppPredictiveBackPageTransitionsBuilder();

  static const _delegate = PredictiveBackPageTransitionsBuilder();

  @override
  Duration get transitionDuration => _delegate.transitionDuration;

  @override
  Duration get reverseTransitionDuration => _delegate.reverseTransitionDuration;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (route.settings.name != '/videoV') {
      return AnimatedBuilder(
        animation: secondaryAnimation,
        child: child,
        builder: (context, child) =>
            _VideoRouteAnimations.drives(secondaryAnimation)
            ? child!
            : _delegate.buildTransitions(
                route,
                context,
                animation,
                secondaryAnimation,
                child!,
              ),
      );
    }
    final arguments = route.settings.arguments;
    final token = arguments is Map
        ? arguments[videoTransitionTokenKey] as VideoTransitionToken?
        : null;
    if (arguments is Map) {
      (arguments[videoDetailEntryOverlayKey]
              as VideoDetailEntryOverlayController?)
          ?.bindRouteAnimation(route.offstage ? null : animation);
    }
    _VideoRouteAnimations.register(animation);
    return _VideoPredictiveBackDriver(
      route: route,
      animation: animation,
      token: token,
      enablePredictiveBack: true,
      child: child,
    );
  }
}

/// Preserves the same video back-button transition when predictive back is off.
class AppZoomPageTransitionsBuilder extends PageTransitionsBuilder {
  const AppZoomPageTransitionsBuilder();

  static const _delegate = ZoomPageTransitionsBuilder();

  @override
  DelegatedTransitionBuilder? get delegatedTransition => _delegatedTransition;

  static Widget? _delegatedTransition(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    bool allowSnapshotting,
    Widget? child,
  ) {
    final delegatedTransition = _delegate.delegatedTransition;
    if (delegatedTransition == null) {
      return child;
    }
    return AnimatedBuilder(
      animation: secondaryAnimation,
      child: child ?? const SizedBox.shrink(),
      builder: (context, child) =>
          _VideoRouteAnimations.drives(secondaryAnimation)
          ? child!
          : delegatedTransition(
                  context,
                  animation,
                  secondaryAnimation,
                  allowSnapshotting,
                  child,
                ) ??
                child!,
    );
  }

  @override
  Duration get transitionDuration => _delegate.transitionDuration;

  @override
  Duration get reverseTransitionDuration => _delegate.reverseTransitionDuration;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (route.settings.name != '/videoV') {
      return AnimatedBuilder(
        animation: secondaryAnimation,
        child: child,
        builder: (context, child) =>
            _VideoRouteAnimations.drives(secondaryAnimation)
            ? child!
            : _delegate.buildTransitions(
                route,
                context,
                animation,
                secondaryAnimation,
                child!,
              ),
      );
    }
    final arguments = route.settings.arguments;
    final token = arguments is Map
        ? arguments[videoTransitionTokenKey] as VideoTransitionToken?
        : null;
    if (arguments is Map) {
      (arguments[videoDetailEntryOverlayKey]
              as VideoDetailEntryOverlayController?)
          ?.bindRouteAnimation(route.offstage ? null : animation);
    }
    _VideoRouteAnimations.register(animation);
    return _VideoPredictiveBackDriver(
      route: route,
      animation: animation,
      token: token,
      enablePredictiveBack: false,
      child: child,
    );
  }
}

/// Keeps Cupertino navigation for ordinary routes while giving video details
/// the same shared-media exit on Apple platforms.
class AppCupertinoVideoPageTransitionsBuilder extends PageTransitionsBuilder {
  const AppCupertinoVideoPageTransitionsBuilder();

  static const _delegate = CupertinoPageTransitionsBuilder();

  @override
  DelegatedTransitionBuilder? get delegatedTransition => _delegatedTransition;

  static Widget? _delegatedTransition(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    bool allowSnapshotting,
    Widget? child,
  ) {
    final delegatedTransition = _delegate.delegatedTransition;
    if (delegatedTransition == null) {
      return child;
    }
    return AnimatedBuilder(
      animation: secondaryAnimation,
      child: child ?? const SizedBox.shrink(),
      builder: (context, child) =>
          _VideoRouteAnimations.drives(secondaryAnimation)
          ? child!
          : delegatedTransition(
                  context,
                  animation,
                  secondaryAnimation,
                  allowSnapshotting,
                  child,
                ) ??
                child!,
    );
  }

  @override
  Duration get transitionDuration => _delegate.transitionDuration;

  @override
  Duration get reverseTransitionDuration => _delegate.reverseTransitionDuration;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (route.settings.name != '/videoV') {
      return AnimatedBuilder(
        animation: secondaryAnimation,
        child: child,
        builder: (context, child) =>
            _VideoRouteAnimations.drives(secondaryAnimation)
            ? child!
            : _delegate.buildTransitions(
                route,
                context,
                animation,
                secondaryAnimation,
                child!,
              ),
      );
    }
    final arguments = route.settings.arguments;
    final token = arguments is Map
        ? arguments[videoTransitionTokenKey] as VideoTransitionToken?
        : null;
    if (arguments is Map) {
      (arguments[videoDetailEntryOverlayKey]
              as VideoDetailEntryOverlayController?)
          ?.bindRouteAnimation(route.offstage ? null : animation);
    }
    _VideoRouteAnimations.register(animation);
    return _VideoPredictiveBackDriver(
      route: route,
      animation: animation,
      token: token,
      enablePredictiveBack: false,
      child: child,
    );
  }
}

abstract final class _VideoRouteAnimations {
  static final Set<Animation<double>> _animations =
      HashSet<Animation<double>>.identity();

  static void register(Animation<double> animation) {
    _animations.add(animation);
  }

  static void unregister(Animation<double> animation) {
    _animations.remove(animation);
  }

  static bool drives(Animation<double> animation) {
    final candidateChain = _animationChain(animation);
    for (final registered in _animations) {
      if (_animationChain(registered).any(candidateChain.contains)) {
        return true;
      }
    }
    return false;
  }

  static Set<Animation<double>> _animationChain(Animation<double> animation) {
    final chain = HashSet<Animation<double>>.identity();
    Animation<double>? current = animation;
    while (current != null && chain.add(current)) {
      current = switch (current) {
        ProxyAnimation(:final parent) => parent,
        ReverseAnimation(:final parent) => parent,
        CurvedAnimation(:final parent) => parent,
        _ => null,
      };
    }
    return chain;
  }
}

double _sourceHandoffForExitProgress(double progress) {
  final normalized =
      ((progress - videoDetailSourceHandoffStart) /
              (videoDetailSourceHandoffEnd - videoDetailSourceHandoffStart))
          .clamp(0.0, 1.0)
          .toDouble();
  return Curves.easeInOutCubic.transform(normalized);
}

class _VideoPredictiveBackDriver extends StatefulWidget {
  const _VideoPredictiveBackDriver({
    required this.route,
    required this.animation,
    required this.token,
    required this.enablePredictiveBack,
    required this.child,
  });

  final PageRoute<dynamic> route;
  final Animation<double> animation;
  final VideoTransitionToken? token;
  final bool enablePredictiveBack;
  final Widget child;

  @override
  State<_VideoPredictiveBackDriver> createState() =>
      _VideoPredictiveBackDriverState();
}

class _VideoPredictiveBackDriverState extends State<_VideoPredictiveBackDriver>
    with WidgetsBindingObserver {
  final ValueNotifier<double> _progress = ValueNotifier(0);
  late final VideoDetailBackProgressController _backProgress;
  VideoDetailBackPhase _phase = VideoDetailBackPhase.idle;
  VideoReturnTarget? _returnTarget;
  Rect? _exitPlayerRect;
  VideoDetailExitMode? _exitMode;
  bool _isPipExit = false;
  bool _routeCompleted = false;
  double _lastProgress = 0;
  double _commitStartProgress = 0;
  double _commitRouteStartValue = 1;
  bool _installingCommitTail = false;
  double _cancelStartProgress = 0;
  double _programmaticStartProgress = 0;
  double _programmaticStartRouteValue = 1;
  double? _pendingPredictiveBackProgress;
  int? _predictiveBackFrameCallbackId;
  Map<dynamic, dynamic>? get _arguments {
    final arguments = widget.route.settings.arguments;
    return arguments is Map ? arguments : null;
  }

  VideoDetailSession? get _session =>
      _arguments?[videoDetailSessionKey] as VideoDetailSession?;

  bool get _isEnabled =>
      widget.route.isCurrent && widget.route.popGestureEnabled;

  @override
  void initState() {
    super.initState();
    final arguments = _arguments;
    _backProgress = arguments == null
        ? VideoDetailBackProgressController().retain()
        : ensureVideoDetailBackProgress(arguments).retain();
    _VideoRouteAnimations.register(widget.animation);
    _routeCompleted =
        !widget.route.offstage &&
        widget.animation.status == AnimationStatus.completed;
    widget.animation
      ..addListener(_handleAnimationTick)
      ..addStatusListener(_handleAnimationStatus);
    WidgetsBinding.instance.addObserver(this);
    _publishBackProgress(0);
  }

  @override
  void didUpdateWidget(_VideoPredictiveBackDriver oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.animation, widget.animation)) {
      _VideoRouteAnimations.unregister(oldWidget.animation);
      _VideoRouteAnimations.register(widget.animation);
      oldWidget.animation
        ..removeListener(_handleAnimationTick)
        ..removeStatusListener(_handleAnimationStatus);
      widget.animation
        ..addListener(_handleAnimationTick)
        ..addStatusListener(_handleAnimationStatus);
    }
    if (!identical(oldWidget.token, widget.token) && _progress.value == 0) {
      _returnTarget = null;
      _exitMode = null;
      _isPipExit = false;
    }
  }

  @override
  void didChangeMetrics() {
    if (_returnTarget == null) {
      return;
    }
    _returnTarget = null;
    _publishBackProgress(_lastProgress);
    if (mounted) {
      setState(() {});
      _retryReturnTargetAfterLayout();
    }
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) {
    final navigator = widget.route.navigator;
    if (!widget.enablePredictiveBack ||
        backEvent.isButtonEvent ||
        !_isEnabled ||
        _phase != VideoDetailBackPhase.idle ||
        navigator == null ||
        navigator.userGestureInProgress) {
      return false;
    }
    _discardPendingPredictiveBackProgress();
    _phase = VideoDetailBackPhase.predicting;
    try {
      widget.route.handleStartBackGesture(
        progress: math.max(.001, 1 - backEvent.progress),
      );
    } catch (_) {
      // Flutter increments the Navigator gesture count before notifying Hero
      // observers. A throwing observer leaves no binding observer registered
      // to receive cancel/commit, so undo this start before reporting its error.
      _phase = VideoDetailBackPhase.idle;
      try {
        widget.route.handleUpdateBackGestureProgress(progress: 1);
      } catch (error, stack) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stack,
            library: 'PiliMax video navigation',
            context: ErrorDescription('while resetting a failed back gesture'),
          ),
        );
      }
      try {
        // Entry rejected any pre-existing gesture. Only stop the one that
        // this synchronous start added; a failure before it added one is safe.
        if (navigator.userGestureInProgress) {
          navigator.didStopUserGesture();
        }
      } catch (error, stack) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stack,
            library: 'PiliMax video navigation',
            context: ErrorDescription('while ending a failed back gesture'),
          ),
        );
      }
      rethrow;
    }
    _setProgress(backEvent.progress);
    _retryReturnTargetAfterLayout();
    return true;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent backEvent) {
    if (_phase != VideoDetailBackPhase.predicting) {
      return;
    }
    _queuePredictiveBackProgress(backEvent.progress);
  }

  @override
  void handleCancelBackGesture() {
    if (_phase != VideoDetailBackPhase.predicting) {
      return;
    }
    _flushPendingPredictiveBackProgress();
    _cancelStartProgress = _lastProgress;
    _phase = VideoDetailBackPhase.canceling;
    _publishBackProgress(_lastProgress);
    widget.route.handleCancelBackGesture();
    if (!mounted) {
      return;
    }
    if (widget.animation.isCompleted) {
      _finishCancel();
    } else {
      _handleAnimationTick();
    }
  }

  @override
  void handleCommitBackGesture() {
    if (_phase != VideoDetailBackPhase.predicting) {
      return;
    }
    _flushPendingPredictiveBackProgress();
    _commitStartProgress = _lastProgress;
    _phase = VideoDetailBackPhase.committing;
    _publishBackProgress(_lastProgress);
    _commitRouteStartValue = widget.animation.value;
    _installingCommitTail = true;
    try {
      widget.route.handleCommitBackGesture();
    } finally {
      _commitRouteStartValue = widget.animation.value;
      _installingCommitTail = false;
    }
    if (!mounted) {
      return;
    }
    if (widget.route.isCurrent) {
      // A PopScope may veto after Android has already committed the gesture.
      // Treat that outcome exactly like a cancellation and restore the page.
      _cancelStartProgress = _commitStartProgress;
      _phase = VideoDetailBackPhase.canceling;
      _publishBackProgress(_lastProgress);
      if (!widget.animation.isAnimating) {
        // The route's commit handler already ended the Navigator gesture. Set
        // its public transition progress back to the completed position
        // without issuing a second didStopUserGesture notification.
        widget.route.handleUpdateBackGestureProgress(progress: 1);
        if (_phase == VideoDetailBackPhase.canceling &&
            widget.animation.isCompleted) {
          _finishCancel();
          return;
        }
      }
      if (mounted) {
        _handleAnimationTick();
      }
      return;
    }
    if (widget.animation.isDismissed) {
      _phase = VideoDetailBackPhase.dismissed;
      _setProgress(1);
      return;
    }
    if (mounted) {
      _handleAnimationTick();
    }
  }

  void _queuePredictiveBackProgress(double progress) {
    _pendingPredictiveBackProgress = progress.clamp(0.0, 1.0).toDouble();
    if (_predictiveBackFrameCallbackId != null) {
      return;
    }
    _predictiveBackFrameCallbackId = SchedulerBinding.instance
        .scheduleFrameCallback((_) {
          _predictiveBackFrameCallbackId = null;
          final pending = _pendingPredictiveBackProgress;
          _pendingPredictiveBackProgress = null;
          if (pending != null && mounted) {
            _applyPredictiveBackProgress(pending);
          }
        });
  }

  void _flushPendingPredictiveBackProgress() {
    final callbackId = _predictiveBackFrameCallbackId;
    if (callbackId != null) {
      SchedulerBinding.instance.cancelFrameCallbackWithId(callbackId);
      _predictiveBackFrameCallbackId = null;
    }
    final pending = _pendingPredictiveBackProgress;
    _pendingPredictiveBackProgress = null;
    if (pending != null) {
      _applyPredictiveBackProgress(pending);
    }
  }

  void _discardPendingPredictiveBackProgress() {
    final callbackId = _predictiveBackFrameCallbackId;
    if (callbackId != null) {
      SchedulerBinding.instance.cancelFrameCallbackWithId(callbackId);
      _predictiveBackFrameCallbackId = null;
    }
    _pendingPredictiveBackProgress = null;
  }

  void _applyPredictiveBackProgress(double progress) {
    if (!mounted ||
        _phase != VideoDetailBackPhase.predicting ||
        !widget.route.isCurrent) {
      return;
    }
    // Keep a nonzero route value for the commit tail even on a full drag.
    widget.route.handleUpdateBackGestureProgress(
      progress: math.max(.001, 1 - progress),
    );
    _setProgress(progress);
  }

  void _handleAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      if (_phase == VideoDetailBackPhase.canceling) {
        _finishCancel();
        return;
      }
      if (!_routeCompleted) {
        _routeCompleted = true;
        if (mounted) {
          setState(() {});
        }
      }
      _publishBackProgress(_lastProgress);
      return;
    }
    if (status == AnimationStatus.dismissed) {
      if (_phase == VideoDetailBackPhase.predicting) {
        // A fully dragged Android gesture is still reversible until the
        // platform reports commit or cancel.
        _setProgress(1);
        return;
      }
      _phase = VideoDetailBackPhase.dismissed;
      _setProgress(1);
      return;
    }
    if (status == AnimationStatus.reverse &&
        _phase == VideoDetailBackPhase.idle) {
      _programmaticStartRouteValue = widget.animation.value;
      _programmaticStartProgress = _routeCompleted
          ? 0
          : 1 -
                Curves.easeOutCubic.transform(
                  _programmaticStartRouteValue.clamp(0.0, 1.0).toDouble(),
                );
      _phase = VideoDetailBackPhase.programmatic;
      _handleAnimationTick();
    }
  }

  void _finishCancel() {
    _phase = VideoDetailBackPhase.idle;
    _cancelPreparedExit();
    _setProgress(0);
  }

  void _cancelPreparedExit() {
    if (_exitMode == null) {
      return;
    }
    final cancelPreparedExit =
        _arguments?[videoDetailCancelPreparedExitKey] as VoidCallback?;
    cancelPreparedExit?.call();
    _exitMode = null;
    _isPipExit = false;
    _returnTarget = null;
    if (mounted) {
      setState(() {});
    }
  }

  void _handleAnimationTick() {
    switch (_phase) {
      case VideoDetailBackPhase.canceling:
        _setProgress(_cancelTailProgress(1 - widget.animation.value));
        break;
      case VideoDetailBackPhase.programmatic:
        _setProgress(_programmaticProgress(widget.animation.value));
        break;
      case VideoDetailBackPhase.committing:
        if (!_installingCommitTail) {
          _setProgress(_commitTailProgress(widget.animation.value));
        }
        break;
      case VideoDetailBackPhase.idle:
      case VideoDetailBackPhase.predicting:
      case VideoDetailBackPhase.dismissed:
        break;
    }
  }

  double _cancelTailProgress(double routeExitProgress) {
    final normalized = _cancelStartProgress <= 0
        ? 1.0
        : (1 - routeExitProgress / _cancelStartProgress)
              .clamp(0.0, 1.0)
              .toDouble();
    return lerpDouble(
      _cancelStartProgress,
      0,
      Curves.easeOutCubic.transform(normalized),
    )!;
  }

  double _commitTailProgress(double routeValue) {
    final normalized = _commitRouteStartValue <= 0
        ? 1.0
        : (1 - routeValue / _commitRouteStartValue).clamp(0.0, 1.0).toDouble();
    return lerpDouble(
      _commitStartProgress,
      1,
      Curves.easeOutCubic.transform(normalized),
    )!;
  }

  double _programmaticProgress(double routeValue) {
    final normalized = _programmaticStartRouteValue <= 0
        ? 1.0
        : (1 - routeValue / _programmaticStartRouteValue)
              .clamp(0.0, 1.0)
              .toDouble();
    return lerpDouble(
      _programmaticStartProgress,
      1,
      Curves.easeInOutCubic.transform(normalized),
    )!;
  }

  void _setProgress(double value) {
    final next = value.clamp(0.0, 1.0).toDouble();
    var preparedExit = false;
    if (_exitMode == null && next > 0) {
      final prepareForExit =
          _arguments?[videoDetailPrepareForExitKey]
              as VideoDetailPrepareForExit?;
      final exitMode = prepareForExit?.call() ?? VideoDetailExitMode.detail;
      _exitMode = exitMode;
      _isPipExit =
          exitMode == VideoDetailExitMode.detail && _shouldUsePipExit();
      preparedExit = true;
      if (exitMode == VideoDetailExitMode.entryReverse ||
          exitMode == VideoDetailExitMode.errorFallback) {
        _returnTarget = null;
      } else if (_isPipExit) {
        // PiP has no source-card destination. Keep the page as one reversible
        // live layer until a successful pop starts the mini-window handoff.
        _returnTarget = null;
      } else {
        _resolveReturnTarget();
      }
    } else if (!_isPipExit &&
        _returnTarget == null &&
        next > 0 &&
        _exitMode != VideoDetailExitMode.entryReverse &&
        _exitMode != VideoDetailExitMode.errorFallback) {
      _resolveReturnTarget();
    }
    _lastProgress = next;
    _publishBackProgress(next);
    if (preparedExit && mounted) {
      setState(() {});
    }
    if (_phase == VideoDetailBackPhase.committing &&
        _progress.value == next &&
        mounted) {
      // The geometry may already be at 100%, while opacity still changes.
      setState(() {});
    }
    if (_progress.value != next) {
      _progress.value = next;
    }
  }

  void _resolveReturnTarget() {
    if (_isPipExit) {
      return;
    }
    final session = _session;
    final token = widget.token;
    final canReturnToSource =
        token != null &&
        (session == null ||
            (session.matchesLaunchContent &&
                session.launchContentKey == token.contentKey));
    final measure = _arguments?[videoDetailPlayerBoundsKey];
    _exitPlayerRect = measure is Rect? Function() ? measure() : null;
    _returnTarget = canReturnToSource
        ? VideoTransitionRegistry.resolveReturn(token)
        : null;
  }

  bool _shouldUsePipExit() {
    final intent = _arguments?[videoDetailPipExitIntentKey];
    return intent is VideoDetailPipExitIntent && intent();
  }

  void _retryReturnTargetAfterLayout() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _phase == VideoDetailBackPhase.idle ||
          _phase == VideoDetailBackPhase.dismissed ||
          _lastProgress <= 0 ||
          _returnTarget != null ||
          _isPipExit ||
          _exitMode == VideoDetailExitMode.entryReverse ||
          _exitMode == VideoDetailExitMode.errorFallback) {
        return;
      }
      _resolveReturnTarget();
      if (_returnTarget == null) {
        return;
      }
      _publishBackProgress(_lastProgress);
      setState(() {});
    });
  }

  double _handoff(double progress) {
    if (_phase == VideoDetailBackPhase.predicting ||
        _phase == VideoDetailBackPhase.canceling) {
      return 0;
    }
    if (_phase != VideoDetailBackPhase.committing) {
      return _sourceHandoffForExitProgress(progress);
    }
    if (_installingCommitTail) return 0;
    final duration = videoDetailCommitTailDuration(_commitStartProgress)
        .inMilliseconds;
    final remaining = _commitRouteStartValue <= 0
        ? 0.0
        : widget.animation.value / _commitRouteStartValue;
    return Curves.easeInOut.transform(
      (1 - remaining * duration / 105).clamp(0.0, 1.0).toDouble(),
    );
  }

  void _publishBackProgress(double exitProgress) {
    final routeValue = _phase == VideoDetailBackPhase.predicting
        ? 1 - exitProgress
        : widget.animation.value;
    _backProgress.update(
      phase: _phase,
      exitProgress: exitProgress,
      routeValue: routeValue,
      sourceHandoff: _returnTarget == null ? 0 : _handoff(exitProgress),
      hasSourceTarget: _returnTarget != null,
    );
  }

  @override
  void dispose() {
    _discardPendingPredictiveBackProgress();
    _VideoRouteAnimations.unregister(widget.animation);
    WidgetsBinding.instance.removeObserver(this);
    widget.animation
      ..removeListener(_handleAnimationTick)
      ..removeStatusListener(_handleAnimationStatus);
    _progress.dispose();
    _backProgress.release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final routeDrivenTokenlessExit =
        widget.token == null &&
        (!_routeCompleted || _exitMode == VideoDetailExitMode.routeComposite);
    final Widget page;
    final isPipReplacementEntry =
        !_routeCompleted &&
        widget.token == null &&
        _arguments?[videoDetailPipReplacementKey] == true;
    if (isPipReplacementEntry) {
      final fade = CurveTween(
        curve: Curves.easeOutCubic,
      ).animate(widget.animation);
      final disableMovement =
          MediaQuery.maybeOf(context)?.disableAnimations ?? false;
      page = FadeTransition(
        opacity: fade,
        child: disableMovement
            ? widget.child
            : ScaleTransition(
                scale: Tween<double>(begin: .985, end: 1).animate(fade),
                child: widget.child,
              ),
      );
    } else if (routeDrivenTokenlessExit) {
      page = FadeTransition(opacity: widget.animation, child: widget.child);
    } else {
      page = widget.child;
    }
    return ValueListenableBuilder<double>(
      valueListenable: _progress,
      child: RepaintBoundary(
        child: SizedBox.expand(child: page),
      ),
      builder: (context, progress, child) {
        final reversesWithRouteAnimation =
            _exitMode == VideoDetailExitMode.entryReverse ||
            routeDrivenTokenlessExit;
        if (reversesWithRouteAnimation) {
          return child!;
        }
        return VideoPageExitTransition(
          progress: progress,
          returnTarget: _returnTarget,
          playerRect: _exitPlayerRect,
          token: widget.token,
          handoff: _handoff(progress),
          child: child!,
        );
      },
    );
  }
}

class VideoPageExitTransition extends StatelessWidget {
  const VideoPageExitTransition({
    super.key,
    required this.progress,
    required this.returnTarget,
    this.playerRect,
    this.token,
    this.handoff,
    required this.child,
  });

  final double progress;
  final VideoReturnTarget? returnTarget;
  final Rect? playerRect;
  final VideoTransitionToken? token;
  final double? handoff;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        if (size.isEmpty) {
          return child;
        }
        final target = returnTarget;
        final hasSharedTarget = target != null && !target.rect.isEmpty;
        final geometry = hasSharedTarget
            ? target.isResponsiveReflow
                  ? _responsiveReflowGeometry(size)
                  : _sharedElementGeometry(size, target)
            : _fallbackGeometry(size);
        return _combinedPageLayer(geometry, size);
      },
    );
  }

  _VideoExitGeometry _fallbackGeometry(Size size) {
    final scale = lerpDouble(1, 0.92, progress)!;
    final opacity = 1 - _interval(progress, 0.62, 1);
    final scaledSize = size * scale;
    final currentRect = Rect.fromCenter(
      center: (Offset.zero & size).center,
      width: scaledSize.width,
      height: scaledSize.height,
    );
    return _VideoExitGeometry(
      clipRect: currentRect,
      visibleClipRect: currentRect,
      contentTransform: Matrix4.identity()
        ..translateByDouble(currentRect.left, currentRect.top, 0, 1)
        ..scaleByDouble(scale, scale, 1, 1),
      borderRadius: 24 * progress,
      bodyHandoff: handoff ?? (1 - opacity),
    );
  }

  _VideoExitGeometry _sharedElementGeometry(
    Size size,
    VideoReturnTarget target,
  ) {
    final player = playerRect;
    final cover = target.mediaRect;
    final visible = target.mediaVisibleRect;
    if (player == null ||
        player.isEmpty ||
        !player.isFinite ||
        cover == null ||
        cover.isEmpty ||
        !cover.isFinite ||
        visible == null ||
        visible.isEmpty ||
        !visible.isFinite) {
      return _fallbackGeometry(size);
    }

    // Fit the live player inside the thumbnail. A clipped launch hit area
    // must never crop the video while the gesture is in progress.
    final fit = math.min(
      cover.width / player.width,
      cover.height / player.height,
    );
    final scale = lerpDouble(1, fit, progress)!;
    final center = Offset.lerp(player.center, cover.center, progress)!;
    final offset = center - player.center * scale;
    final media = (player.topLeft * scale + offset) & (player.size * scale);
    // Retire the surrounding page independently of the media transform.
    // In particular a wide list row can be shorter than the scaled player.
    final remaining =
        1 - Curves.easeOut.transform(_interval(progress, 0, 0.85));
    final clip = Rect.fromLTRB(
      media.left - player.left * scale * remaining,
      media.top - player.top * scale * remaining,
      media.right +
          math.max(0.0, size.width - player.right) * scale * remaining,
      media.bottom +
          math.max(0.0, size.height - player.bottom) * scale * remaining,
    );
    final radius = _maxRadius(target.mediaBorderRadius ?? target.borderRadius);
    return _VideoExitGeometry(
      clipRect: clip,
      visibleClipRect: clip,
      contentTransform: Matrix4.identity()
        ..translateByDouble(offset.dx, offset.dy, 0, 1)
        ..scaleByDouble(scale, scale, 1, 1),
      borderRadius: lerpDouble(0, radius, progress)!,
      media: media,
      bodyHandoff: handoff ?? _sourceHandoffForExitProgress(progress),
    );
  }

  _VideoExitGeometry _responsiveReflowGeometry(Size size) {
    final screenRect = Offset.zero & size;
    return _VideoExitGeometry(
      clipRect: screenRect,
      visibleClipRect: screenRect,
      contentTransform: Matrix4.identity(),
      borderRadius: 0,
      bodyHandoff: handoff ?? _sourceHandoffForExitProgress(progress),
    );
  }

  Widget _combinedPageLayer(_VideoExitGeometry geometry, Size size) {
    Widget content = Transform(
      alignment: Alignment.topLeft,
      transform: geometry.contentTransform,
      transformHitTests: false,
      child: child,
    );
    final target = returnTarget;
    final media = geometry.media;
    final image = token?.infoImage;
    final horizontal =
        target?.layout == VideoTransitionSourceLayout.horizontalRow;
    final cover = target?.mediaRect;
    final surface = token?.sourceSurfaceColor ?? Colors.black;
    final card = target == null || media == null || image == null
        ? null
        : Rect.lerp(Offset.zero & size, target.rect, progress)!;
    final fade = Curves.easeInOut.transform(_interval(progress, .14, .62));
    final reveal = Curves.easeInOut.transform(_interval(progress, .32, .8));
    // Keep the live subtree at a fixed slot for the whole gesture, including
    // cancellation. Only obscure the detail area outside the player.
    final layers = <Widget>[
      if (card != null)
        Positioned.fromRect(
          rect: card,
          child: ColoredBox(color: surface),
        ),
      KeyedSubtree(
        key: const ValueKey('live-page'),
        child: ClipRect(
          clipper: _VideoExitRectClipper(geometry.visibleClipRect),
          child: ClipRRect(
            clipper: _VideoExitClipper(geometry.clipRRect),
            clipBehavior: progress <= 0 ? Clip.none : Clip.antiAlias,
            child: content,
          ),
        ),
      ),
    ];
    if (card != null &&
        media != null &&
        target != null &&
        cover != null &&
        image != null) {
      if (media.bottom < card.bottom) {
        layers.add(
          Positioned.fromRect(
            rect: Rect.fromLTRB(
              card.left,
              media.bottom,
              card.right,
              card.bottom,
            ),
            child: ColoredBox(color: surface.withValues(alpha: fade)),
          ),
        );
      }
      final width = horizontal
          ? target.rect.right - cover.right
          : target.rect.width;
      final height = horizontal
          ? target.rect.height
          : target.rect.bottom - cover.bottom;
      final available = horizontal
          ? card.right - media.right
          : card.bottom - media.bottom;
      if (available > 0 && width > 0 && height > 0 && reveal > 0) {
        final factor = math.min(1.0, available / (horizontal ? width : height));
        final strip = Rect.fromLTWH(
          horizontal ? card.right - width * factor : card.left,
          horizontal
              ? card.top
              : media.bottom +
                    (cover.bottom - media.bottom).clamp(
                      0.0,
                      math.max(0.0, available - height),
                    ),
          horizontal ? width * factor : card.width,
          horizontal ? card.height : height * factor,
        );
        layers.add(
          Positioned.fromRect(
            rect: strip,
            child: Opacity(
              opacity: reveal * factor,
              child: RawImage(
                image: image,
                fit: BoxFit.contain,
                alignment: Alignment.topLeft,
              ),
            ),
          ),
        );
      }
    }
    final outer = card ?? (Offset.zero & size);
    return Opacity(
      opacity: geometry.bodyOpacity,
      child: ClipRRect(
        clipper: _VideoExitClipper(
          RRect.fromRectAndRadius(
            outer,
            Radius.circular(
              target == null ? 0 : _maxRadius(target.borderRadius) * progress,
            ),
          ),
        ),
        clipBehavior: card == null ? Clip.none : Clip.antiAlias,
        child: Stack(fit: StackFit.expand, children: layers),
      ),
    );
  }

  static double _maxRadius(BorderRadius radius) => [
    radius.topLeft.x,
    radius.topRight.x,
    radius.bottomLeft.x,
    radius.bottomRight.x,
  ].reduce((a, b) => a > b ? a : b);

  static double _interval(double value, double begin, double end) {
    if (value <= begin) {
      return 0;
    }
    if (value >= end) {
      return 1;
    }
    return (value - begin) / (end - begin);
  }
}

final class _VideoExitGeometry {
  const _VideoExitGeometry({
    required this.clipRect,
    required this.visibleClipRect,
    required this.contentTransform,
    required this.borderRadius,
    required this.bodyHandoff,
    this.media,
  });

  final Rect clipRect;
  final Rect visibleClipRect;
  final Matrix4 contentTransform;
  final double borderRadius;
  final Rect? media;
  final double bodyHandoff;

  double get bodyOpacity => 1 - bodyHandoff;

  RRect get clipRRect => RRect.fromRectAndRadius(
    clipRect,
    Radius.circular(borderRadius),
  );
}

final class _VideoExitRectClipper extends CustomClipper<Rect> {
  const _VideoExitRectClipper(this.rect);

  final Rect rect;

  @override
  Rect getClip(Size size) => rect;

  @override
  bool shouldReclip(_VideoExitRectClipper oldClipper) =>
      oldClipper.rect != rect;
}

final class _VideoExitClipper extends CustomClipper<RRect> {
  const _VideoExitClipper(this.clipRRect);

  final RRect clipRRect;

  @override
  RRect getClip(Size size) => clipRRect;

  @override
  Rect getApproximateClipRect(Size size) => clipRRect.outerRect;

  @override
  bool shouldReclip(_VideoExitClipper oldClipper) =>
      oldClipper.clipRRect != clipRRect;
}
