import 'package:expense_tracker/core/auth/auth_session_service.dart';
import 'package:expense_tracker/features/settlements/presentation/bloc/record_settlement_event.dart';
import 'package:expense_tracker/features/settlements/presentation/bloc/record_settlement_state.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logging/logging.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

/// Records one payment. It needs the server, which checks who owes whom, so it
/// is not queued while offline.
class RecordSettlementBloc
    extends Bloc<SubmitSettlement, RecordSettlementState> {
  RecordSettlementBloc({
    required this.supabase,
    required this.authSessionService,
    required this.amount,
  }) : super(const RecordSettlementState()) {
    on<SubmitSettlement>(_onSubmit);
  }

  final SupabaseClient supabase;
  final AuthSessionService authSessionService;
  final double amount;
  final _log = Logger('RecordSettlementBloc');

  // The same for every attempt. If the server saved the payment but its answer
  // got lost, trying again must not record it twice.
  final String _id = const Uuid().v4();
  static const _alreadyExists = '23505';

  Future<void> _onSubmit(
    SubmitSettlement event,
    Emitter<RecordSettlementState> emit,
  ) async {
    if (state.status == FormStatus.processing ||
        state.status == FormStatus.success) {
      return;
    }
    emit(const RecordSettlementState(FormStatus.processing));
    try {
      final user = authSessionService.currentUser;
      if (user == null) throw const AuthException('Not signed in');
      await supabase.from('settlements').insert({
        'id': _id,
        'group_id': event.groupId,
        'from_user_id': user.id,
        'to_user_id': event.receiverId,
        'amount': amount,
        'currency': event.currency,
      });
      emit(const RecordSettlementState(FormStatus.success));
    } catch (e, s) {
      if (e is PostgrestException && e.code == _alreadyExists) {
        emit(const RecordSettlementState(FormStatus.success));
        return;
      }
      _log.severe('Failed to record settlement: $e\n$s');
      emit(
        const RecordSettlementState(
          FormStatus.failure,
          'Could not save the payment. Check your internet and try again.',
        ),
      );
    }
  }
}
