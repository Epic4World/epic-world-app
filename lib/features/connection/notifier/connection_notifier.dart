import 'dart:async';

import 'package:advanced_in_app_review/advanced_in_app_review.dart';
import 'package:dio/dio.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hiddify/core/haptic/haptic_service.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/preferences/general_preferences.dart';
import 'package:hiddify/core/router/dialog/dialog_notifier.dart';
import 'package:hiddify/features/connection/data/connection_data_providers.dart';
import 'package:hiddify/features/connection/data/connection_repository.dart';
import 'package:hiddify/features/connection/model/connection_failure.dart';
import 'package:hiddify/features/connection/model/connection_status.dart';
import 'package:hiddify/features/connection/model/startup_connection.dart';
import 'package:hiddify/features/profile/data/profile_data_providers.dart';
import 'package:hiddify/features/profile/data/profile_path_resolver.dart';
import 'package:hiddify/features/profile/data/profile_repository.dart';
import 'package:hiddify/features/profile/model/profile_entity.dart';
import 'package:hiddify/features/profile/notifier/active_profile_notifier.dart';
import 'package:hiddify/features/profile/notifier/profile_notifier.dart';
import 'package:hiddify/features/stats/notifier/stats_notifier.dart';
import 'package:hiddify/features/window/notifier/window_notifier.dart';
import 'package:hiddify/hiddifycore/generated/v2/hcore/hcore.pb.dart';
import 'package:hiddify/hiddifycore/hiddify_core_service_provider.dart';
import 'package:hiddify/singbox/model/core_status.dart';
import 'package:hiddify/utils/utils.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:rxdart/rxdart.dart';
import 'package:sentry/sentry.dart';

part 'connection_notifier.g.dart';

/// Google Play's review prompt, once, after the user has really used a connection: connected for
/// [_reviewAfter] with more than [_reviewMinDownload] downloaded through it. The app keeps its own
/// once-only flag and its own conditions, so none of the package's (installed for days, launched
/// often, ...) holds it back.
const _reviewAfter = Duration(minutes: 5);
const _reviewMinDownload = 5 * 1024 * 1024;
final _storeReview = AdvancedInAppReview()
  ..setMinDaysAfterInstall(0)
  ..setMinLaunchTimes(0)
  ..setMinDaysBeforeRemind(0)
  ..setMinSecondsBeforeShowDialog(0);

@Riverpod(keepAlive: true)
class ConnectionNotifier extends _$ConnectionNotifier with AppLogger {
  ProviderSubscription<AsyncValue<SystemInfo>>? _storeReviewWatch;

  /// Follows the connection's traffic and asks for the review once it has been up for
  /// [_reviewAfter] and downloaded [_reviewMinDownload]. Android only, and only until it was asked.
  void _watchForStoreReview() {
    _stopStoreReviewWatch();
    if (!PlatformUtils.isAndroid || ref.read(Preferences.storeReviewedByUser)) return;
    final connectedAt = DateTime.now();
    var asking = false;
    _storeReviewWatch = ref.listen(statsNotifierProvider, (_, stats) async {
      // the core counts from the start of its service, so this is this connection's download
      final downloaded = stats.value?.downlinkTotal.toInt() ?? 0;
      if (asking || downloaded < _reviewMinDownload || DateTime.now().difference(connectedAt) < _reviewAfter) {
        return;
      }
      asking = true;
      final result = await _storeReview.requestReviewIfEligible();
      switch (result.status) {
        case ReviewRequestStatus.requested:
          await ref.read(Preferences.storeReviewedByUser.notifier).update(true);
          _stopStoreReviewWatch();
        // in the background, or a request still open: a later update tries again
        case ReviewRequestStatus.appNotActive || ReviewRequestStatus.alreadyPending:
          asking = false;
        default:
          loggy.debug("store review not requested: $result");
          _stopStoreReviewWatch();
      }
    });
  }

  void _stopStoreReviewWatch() {
    _storeReviewWatch?.close();
    _storeReviewWatch = null;
  }

  @override
  Stream<ConnectionStatus> build() async* {
    if (PlatformUtils.isIOS) {
      await _connectionRepo.setup().mapLeft((l) {
        loggy.error("error setting up connection repository", l);
      }).run();
    }

    // Riverpod closes what ref.listen opened as the notifier rebuilds or goes
    ref.onDispose(() => _storeReviewWatch = null);
    listenSelf((previous, next) {
      if (previous == next) return;
      if (next case AsyncData(value: Connected())) {
        if (previous case AsyncData(:final value) when !value.isConnected) _watchForStoreReview();
      } else {
        // every new connection starts its minutes and its download from zero
        _stopStoreReviewWatch();
      }
    });

    ref.listen(activeProfileProvider.select((value) => value.asData?.value), (previous, next) async {
      if (previous == null) return;
      final shouldReconnect = next == null || previous.id != next.id;
      if (shouldReconnect) {
        await reconnect(next);
      }
    });
    // Do not watch coreRestartSignal here. A mid-connect client switch (macOS stop-before-start)
    // increments that signal, rebuilds this stream to Disconnected, and leaves SingleCall locked so
    // further taps are ignored with no error. Proxy/stats notifiers already watch the signal.

    yield* _connectionRepo.watchConnectionStatus().doOnData((event) {
      // A failed startup attempt is retried (see _restoreWithRetries): the user still wants to be
      // connected, and clearing it here made the first retry give up as if they had disconnected.
      if (event case Disconnected(connectionFailure: final _?) when PlatformUtils.isDesktop && !_restoring) {
        Future.microtask(() => ref.read(Preferences.startedByUser.notifier).update(false));
      }
      // One call for every status buried failures at info, next to the ordinary
      // comings and goings. A failure carries the core's own panic text, which
      // is the last thing that should need hunting for.
      final status = "connection status: ${event.format()}";
      if (event case Disconnected(connectionFailure: final _?)) {
        loggy.error(status);
      } else {
        loggy.info(status);
      }
    });
  }

  ConnectionRepository get _connectionRepo => ref.read(connectionRepositoryProvider);

  Future<void> mayConnect() async {
    if (state case AsyncData(:final value)) {
      if (value case Disconnected()) await _connect();
    }
  }

  /// Restores the tunnel on desktop start when the user had it running before quitting,
  /// so a session started manually survives a reboot or an autostart login.
  Future<void> restoreConnectionOnStartup() async {
    final startedByUser = ref.read(Preferences.startedByUser);
    final activeProfile = await ref.read(activeProfileProvider.future);
    // macOS can restore a running system VPN during core setup. Reconnecting
    // it here would unnecessarily stop and restart that tunnel.
    final coreStatus = ref.read(hiddifyCoreServiceProvider).currentState;
    final shouldRestore = shouldRestoreConnectionOnStartup(
      isDesktop: PlatformUtils.isDesktop,
      startedByUser: startedByUser,
      hasActiveProfile: activeProfile != null,
      isAlreadyRunning:
          coreStatus is CoreStarted ||
          coreStatus is CoreWaiting ||
          coreStatus is CoreNoAvailableProxies ||
          coreStatus is CoreStarting,
    );
    if (!shouldRestore) {
      loggy.debug("no previous connection to restore");
      return;
    }
    loggy.info("restoring previous connection on startup");
    await ref.read(Preferences.startedByUser.notifier).update(true);
    // Not awaited: the retries can take longer than bootstrap should wait.
    unawaited(_restoreWithRetries());
  }

  /// Tries the startup connect up to [startupConnectAttempts] times. Only the last failure
  /// is shown, with the window brought up first: an autostart launch runs in the tray, where
  /// the error dialog would go unseen. A user disconnect or a tunnel already up ends the retries.
  Future<void> _restoreWithRetries() async {
    _restoring = true;
    try {
      await _tryRestore();
    } finally {
      _restoring = false;
    }
  }

  /// Set while the startup connect is being retried.
  bool _restoring = false;

  Future<void> _tryRestore() async {
    for (var attempt = 1; attempt <= startupConnectAttempts; attempt++) {
      if (attempt > 1) {
        await Future<void>.delayed(startupConnectRetryDelay(attempt));
        if (!ref.read(Preferences.startedByUser)) {
          loggy.info("startup connect: user stopped it, not retrying");
          return;
        }
        if (state.value case final value? when value is! Disconnected) {
          loggy.info("startup connect: status is ${value.runtimeType}, not retrying");
          return;
        }
        loggy.info("startup connect: attempt $attempt of $startupConnectAttempts");
      }
      final isLast = attempt == startupConnectAttempts;
      final failure = await _connect(reportFailure: isLast, showWindowOnFailure: isLast);
      if (failure == null) return;
      if (!isLast) loggy.warning("startup connect attempt $attempt failed, retrying", failure);
    }
  }

  Future<void> toggleConnection() async {
    final haptic = ref.read(hapticServiceProvider.notifier);
    if (state case AsyncError()) {
      await haptic.lightImpact();
      await _connect(refreshSubscription: true);
    } else if (state case AsyncData(:final value)) {
      switch (value) {
        case Disconnected():
          await haptic.lightImpact();
          await ref.read(Preferences.startedByUser.notifier).update(true);
          await _connect(refreshSubscription: true);
        // the core cancels a start or a hot reload that a stop comes after, so a stop is always
        // allowed, however early
        case Connected() || Waiting() || NoAvailableProxies() || Connecting() || HotReloading():
          await haptic.mediumImpact();
          await ref.read(Preferences.startedByUser.notifier).update(false);
          await _disconnect();
        default:
          loggy.warning("switching status, debounce");
      }
    }
  }

  Future<void> reconnect(ProfileEntity? profile) async {
    if (state case AsyncData(:final value) when value.isRunning) {
      if (profile == null) {
        loggy.info("no active profile, disconnecting");
        return _disconnect();
      }
      loggy.info("active profile changed, reconnecting");
      await ref.read(Preferences.startedByUser.notifier).update(true);
      await _connectionRepo.reconnect(profile, ref.read(Preferences.disableMemoryLimit)).mapLeft((err) async {
        loggy.warning("error reconnecting", err);
        state = AsyncError(err, StackTrace.current);
        await ref
            .read(dialogNotifierProvider.notifier)
            .showCustomAlertFromErr(err.present(ref.read(translationsProvider).requireValue));
      }).run();
    }
  }

  Future<void> abortConnection() async {
    if (state case AsyncData(:final value)) {
      switch (value) {
        case Connected() || Waiting() || NoAvailableProxies() || Connecting() || HotReloading():
          loggy.debug("aborting connection");
          await _disconnect();
        default:
      }
    }
  }

  final _singleStart = SingleCall();

  /// Bumped on disconnect / stuck-retry so a superseded in-flight connect cannot overwrite UI.
  int _connectEpoch = 0;

  /// Returns the failure when this call's connect failed, null otherwise. With [reportFailure]
  /// off, a failure shows no dialog and keeps the user's intent to connect, so a retry can follow.
  /// [showWindowOnFailure] brings the window to the front before the error dialog.
  /// [refreshSubscription] is for a connect the user tapped: EPIC World refreshes a stale active
  /// subscription first (see [_refreshSubscriptionBeforeConnect]).
  Future<ConnectionFailure?> _connect({
    bool reportFailure = true,
    bool showWindowOnFailure = false,
    bool refreshSubscription = false,
  }) async {
    // UI can show Disconnected while a native start is still blocked on the macOS
    // serial queue. Stacking another start made that worse; cancel once, then retry.
    if (_singleStart.isRunning && (state.value is Disconnected || _singleStart.isStale)) {
      loggy.warning("connect was blocked by a stuck in-flight start; cancelling then retrying");
      _connectEpoch++;
      _singleStart.reset();
      await _connectionRepo.disconnect().mapLeft((err) {
        loggy.debug("cancel-before-retry disconnect: $err");
      }).run();
    }

    final epoch = _connectEpoch;
    ConnectionFailure? failure;
    final ignored = await _singleStart.run(() async {
      failure = await _connectThrottled(
        epoch,
        reportFailure: reportFailure,
        showWindowOnFailure: showWindowOnFailure,
        refreshSubscription: refreshSubscription,
      );
      return false;
    }, onIgnored: true);
    if (ignored) {
      loggy.debug("connect called while another connect is still running, ignoring");
    }
    return failure;
  }

  Future<ConnectionFailure?> _connectThrottled(
    int epoch, {
    required bool reportFailure,
    bool showWindowOnFailure = false,
    bool refreshSubscription = false,
  }) async {
    final initialProfile = await ref.read(activeProfileProvider.future);
    if (initialProfile == null) {
      loggy.info("no active profile, not connecting");
      return null;
    }
    if (epoch != _connectEpoch) return null;
    var activeProfile = initialProfile;
    if (refreshSubscription && initialProfile is RemoteProfileEntity) {
      activeProfile = await _refreshSubscriptionBeforeConnect(initialProfile, epoch) ?? initialProfile;
      if (epoch != _connectEpoch) return null;
    }
    // Read before connecting: a failed start sends the core restart signal, which marks this
    // notifier out of date until the next frame, and debug builds refuse any ref call until then.
    final dialogs = ref.read(dialogNotifierProvider.notifier);
    final t = ref.read(translationsProvider).requireValue;
    final startedByUser = ref.read(Preferences.startedByUser.notifier);
    final window = showWindowOnFailure ? ref.read(windowNotifierProvider.notifier) : null;
    final paths = ref.read(profilePathResolverProvider);
    final profiles = ref.read(profileRepositoryProvider.future);
    final disableMemoryLimit = ref.read(Preferences.disableMemoryLimit);
    // The core reports Starting only once the config is built, about a second
    // later; the app is connecting from here on.
    state = const AsyncData(Connecting());
    ConnectionFailure? failure;
    final connect = _ensureConfig(
      activeProfile,
      paths,
      profiles,
      t,
    ).flatMap((_) => _connectionRepo.connect(activeProfile, disableMemoryLimit));
    await connect.mapLeft((ConnectionFailure err) async {
      if (epoch != _connectEpoch) return;
      failure = err;
      if (!reportFailure) {
        loggy.warning("error connecting, will retry", err);
        state = const AsyncData(Disconnected());
        return;
      }
      loggy.warning("error connecting", err);
      // Prefer Disconnected(failure) over AsyncError so the button shows failed + details,
      // and a late bare Disconnected from the status stream is less likely to erase it.
      state = AsyncData(Disconnected(err));
      if (window != null) {
        await window.show().catchError((Object e) => loggy.warning("could not show the window", e));
      }
      await dialogs.showCustomAlertFromErr(err.present(t));
      loggy.warning(err);
      if (err.toString().contains("panic")) {
        await Sentry.captureException(Exception(err.toString()));
      }
      await startedByUser.update(false);
    }).run();
    return failure;
  }

  /// EPIC World: how long a subscription refresh started by a connect tap may hold the connect
  /// before it gives up and connects with the stored config.
  static const subscriptionRefreshOnConnectTimeout = Duration(seconds: 5);

  /// After cancelling a timed-out refresh, how long the cancelled request may take to let go of
  /// the core before the connect goes on anyway.
  static const _refreshCancelGrace = Duration(seconds: 1);

  /// EPIC World: refreshes [profile] when it is a subscription older than the interval chosen in
  /// settings (see [Preferences.refreshSubscriptionOnConnect]), so a connect tap starts with the
  /// latest servers, also when the provider changed their names on the central panel. Silent: no
  /// refresh when the setting is off, the profile's auto-update is off or it is still fresh; a
  /// failure or [subscriptionRefreshOnConnectTimeout] leaves the stored config in place. Returns
  /// the updated profile when the refresh finished in time, otherwise null.
  Future<ProfileEntity?> _refreshSubscriptionBeforeConnect(RemoteProfileEntity profile, int epoch) async {
    if (!ref.read(Preferences.refreshSubscriptionOnConnect)) return null;
    if (profile.userOverride?.isAutoUpdateDisable ?? false) return null;
    final hours = ref.read(Preferences.refreshSubscriptionOnConnectAfter);
    if (hours > 0) {
      final age = DateTime.now().difference(profile.lastUpdate);
      if (age < Duration(hours: hours)) {
        loggy.debug("subscription [${profile.id}] is fresh (age: $age); not refreshing before connect");
        return null;
      }
    }
    if (epoch != _connectEpoch) return null;
    loggy.info("subscription [${profile.id}] is stale; refreshing before connect");
    final indicator = ref.read(subscriptionRefreshOnConnectProvider.notifier);
    indicator.begin();
    state = const AsyncData(Connecting());
    final cancel = CancelToken();
    final done = Completer<ProfileEntity?>();
    Timer? grace;
    void finish(ProfileEntity? result) {
      if (!done.isCompleted) done.complete(result);
    }

    final update = ref
        .read(updateProfileNotifierProvider(profile.id).notifier)
        .updateProfile(profile, isBulk: true, cancelToken: cancel, reconnectActive: false);
    unawaited(
      update.then(
        (_) async {
          if (done.isCompleted) return;
          try {
            if (ref.read(updateProfileNotifierProvider(profile.id)).hasError) {
              loggy.warning(
                "subscription [${profile.id}] refresh before connect failed; connecting with the stored config",
              );
              finish(null);
              return;
            }
            final repo = await ref.read(profileRepositoryProvider.future);
            final updated = (await repo.getById(profile.id).run()).toNullable();
            finish(updated is RemoteProfileEntity ? updated : null);
          } catch (e) {
            loggy.warning("could not read the refreshed subscription [${profile.id}]", e);
            finish(null);
          }
        },
        onError: (Object e, StackTrace st) {
          loggy.warning("subscription [${profile.id}] refresh before connect failed", e, st);
          finish(null);
        },
      ),
    );
    final timer = Timer(subscriptionRefreshOnConnectTimeout, () {
      if (done.isCompleted) return;
      loggy.info(
        "subscription [${profile.id}] refresh before connect took over "
        "${subscriptionRefreshOnConnectTimeout.inSeconds}s; connecting with the stored config",
      );
      cancel.cancel("refresh before connect timed out");
      // A cancelled download usually ends at once; the grace caps the wait for it.
      grace = Timer(_refreshCancelGrace, () => finish(null));
    });
    try {
      return await done.future;
    } finally {
      timer.cancel();
      grace?.cancel();
      indicator.end();
    }
  }

  /// The profile's config, downloaded again when it is gone and the profile is remote. iOS deleted
  /// the configs with Library/Caches, where they were kept, and the core then failed to open the
  /// file while the app stayed connecting (#2548); a local profile has no other copy, so it fails
  /// with a message that says so. A failed download is shown with its reason (#2811).
  TaskEither<ConnectionFailure, Unit> _ensureConfig(
    ProfileEntity profile,
    ProfilePathResolver paths,
    Future<ProfileRepository> profiles,
    Translations t,
  ) => TaskEither(() async {
    final file = paths.file(profile.id);
    if (await file.exists()) return right(unit);
    loggy.warning("the config of profile [${profile.id}] is missing");
    if (profile is! RemoteProfileEntity) return left(ConnectionFailure.missingConfig(t));
    final updated = await (await profiles).upsertRemote(profile.url, profileId: profile.id).run();
    if (updated.isRight() && await file.exists()) return right(unit);
    final reason = updated.getLeft().toNullable();
    loggy.warning("could not download the missing config again", reason);
    return left(ConnectionFailure.missingConfig(t, reason));
  });

  Future<void> _disconnect() async {
    // Free a stuck connect lock so the next tap can start again.
    _connectEpoch++;
    _singleStart.reset();
    // The core often goes Started → Stopped with no Stopping in between, and the
    // button would hold green "connected" until then. Mirror connect: show
    // disconnecting from the tap.
    state = const AsyncData(Disconnecting());
    await _connectionRepo.disconnect().mapLeft((err) {
      loggy.warning("error disconnecting", err);
      ref
          .read(dialogNotifierProvider.notifier)
          .showCustomAlertFromErr(err.present(ref.read(translationsProvider).requireValue));
      state = AsyncError(err, StackTrace.current);
    }).run();
  }
}

@Riverpod(keepAlive: true)
bool serviceRunning(Ref ref) {
  // ref.watch(coreRestartSignalProvider);
  return ref.watch(connectionNotifierProvider).value?.isRunning ?? false;
}

class SingleCall {
  bool _running = false;
  DateTime? _started;
  int _generation = 0;

  bool get isRunning => _running;

  bool get isStale =>
      _running && _started != null && DateTime.now().difference(_started!) > const Duration(seconds: 25);

  void reset() {
    _generation++;
    _running = false;
    _started = null;
  }

  Future<T> run<T>(Future<T> Function() task, {required T onIgnored}) async {
    if (_running) return onIgnored;

    final generation = _generation;
    _running = true;
    _started = DateTime.now();
    try {
      return await task();
    } finally {
      // A reset can let another task start before this one completes.
      // Only the task that still owns the gate may release it.
      if (generation == _generation) {
        _running = false;
        _started = null;
      }
    }
  }
}

/// Whether the core is hot reloading; only the connection button shows it.

/// EPIC World: whether a connect tap is first refreshing a stale subscription; the connect
/// button shows «به‌روزرسانی سابسکریپشن…» and ignores taps while true.
final subscriptionRefreshOnConnectProvider =
    NotifierProvider<SubscriptionRefreshOnConnectNotifier, bool>(SubscriptionRefreshOnConnectNotifier.new);

class SubscriptionRefreshOnConnectNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void begin() => state = true;

  void end() => state = false;
}
