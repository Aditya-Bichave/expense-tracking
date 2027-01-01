import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:expense_tracker/features/auth/domain/repositories/auth_repository.dart';
import 'package:expense_tracker/core/utils/logger.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:expense_tracker/features/groups/domain/repositories/groups_repository.dart';

part 'deep_link_event.dart';
part 'deep_link_state.dart';

class DeepLinkBloc extends Bloc<DeepLinkEvent, DeepLinkState> {
  final AppLinks _appLinks;
  final GroupsRepository _groupsRepository;
  final AuthRepository _authRepository;
  StreamSubscription<Uri>? _linkSubscription;
  StreamSubscription<AuthState>? _authSubscription;

  DeepLinkBloc(this._appLinks, this._groupsRepository, this._authRepository)
    : super(DeepLinkInitial()) {
    on<DeepLinkStarted>(_onStarted);
    on<DeepLinkReceived>(_onReceived);
    on<DeepLinkManualEntry>(_onManualEntry);
    on<_PasswordRecoveryStarted>((_, emit) => emit(DeepLinkPasswordRecovery()));
  }

  Future<void> _onStarted(
    DeepLinkStarted event,
    Emitter<DeepLinkState> emit,
  ) async {
    _authSubscription ??= _authRepository.authStateChanges.listen((auth) {
      if (auth.event == AuthChangeEvent.passwordRecovery) {
        add(const _PasswordRecoveryStarted());
      }
    }, onError: (_) {});

    // 1. Handle Windows launch arguments
    if (event.args.isNotEmpty) {
      for (final arg in event.args) {
        if (arg.contains('io.supabase.expensetracker://')) {
          final uri = Uri.tryParse(arg);
          if (uri != null) {
            add(DeepLinkReceived(uri));
          } else {
            log.warning("Invalid deep link argument: $arg");
          }
          break;
        }
      }
    }

    // 2. Handle initial link from app_links
    try {
      final initialUri = await _appLinks.getInitialLink();
      if (initialUri != null) {
        add(DeepLinkReceived(initialUri));
      }
    } catch (e, s) {
      log.warning("Failed to get initial link: $e\n$s");
    }

    // 3. Handle stream for runtime links
    _linkSubscription ??= _appLinks.uriLinkStream.listen((uri) {
      add(DeepLinkReceived(uri));
    });
  }

  Future<void> _onReceived(
    DeepLinkReceived event,
    Emitter<DeepLinkState> emit,
  ) async {
    // SECURITY: Sanitize URI for logging to prevent leaking access tokens
    final sanitisedUri = event.uri
        .replace(queryParameters: {}, fragment: '')
        .toString();
    log.info("Deep link received: $sanitisedUri");

    // 1. Sign-in links. The Supabase package exchanges them itself. Doing it
    // here as well would fail, since the code in a link works only once.
    if (event.uri.host == 'login-callback' ||
        event.uri.path == '/login-callback') {
      if (!await _signedIn()) emit(DeepLinkSignInFailed());
      return;
    }

    // 2. Check if it is a join link
    // As a page of the web app, or as the host of the app's own scheme.
    if (event.uri.path.contains('/join') || event.uri.host == 'join') {
      final token = event.uri.queryParameters['token'];
      if (token != null) {
        await _handleJoin(token, emit);
      }
    }
  }

  /// Whether the exchange that is under way ends with a session.
  Future<bool> _signedIn() async {
    bool hasUser() => _authRepository.getCurrentUser().fold(
      (_) => false,
      (user) => user != null,
    );
    if (hasUser()) return true;
    try {
      await _authRepository.authStateChanges
          .firstWhere((auth) => auth.session != null)
          .timeout(const Duration(seconds: 15));
      return true;
    } catch (_) {
      // The link was refused (the error comes through the stream) or nothing
      // came of it.
      return hasUser();
    }
  }

  Future<void> _onManualEntry(
    DeepLinkManualEntry event,
    Emitter<DeepLinkState> emit,
  ) async {
    await _handleJoin(event.token, emit);
  }

  Future<void> _handleJoin(String token, Emitter<DeepLinkState> emit) async {
    emit(DeepLinkProcessing());

    try {
      // 1. Check Auth
      final currentUser = _authRepository.getCurrentUser().fold(
        (_) => null,
        (user) => user,
      );
      if (currentUser == null || currentUser.isAnonymous) {
        // Security Fix: Do not auto-create anonymous accounts.
        // Prompt user to log in instead.
        emit(const DeepLinkError("Please log in to join the group."));
        return;
      }

      // 2. Call Edge Function
      final result = await _groupsRepository.acceptInvite(token);
      await result.fold(
        (failure) async => emit(DeepLinkError(failure.message)),
        (data) async {
          final groupId = data['group_id'] as String;
          final groupName = data['group_name'] as String?;

          // 3. Sync groups to ensure the new group is visible locally
          await _groupsRepository.syncGroups();

          emit(DeepLinkSuccess(groupId: groupId, groupName: groupName));
        },
      );
    } catch (e, s) {
      log.severe("Error handling join: $e\n$s");
      emit(DeepLinkError(e.toString()));
    }
  }

  @override
  Future<void> close() {
    _linkSubscription?.cancel();
    _authSubscription?.cancel();
    return super.close();
  }
}
