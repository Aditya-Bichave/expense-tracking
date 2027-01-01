import 'package:dartz/dartz.dart' show Either;
import 'package:expense_tracker/core/error/failure.dart';
import 'package:expense_tracker/core/utils/logger.dart';
import 'package:expense_tracker/ui_bridge/bridge_circular_progress_indicator.dart';
import 'package:expense_tracker/ui_bridge/bridge_scaffold.dart';
import 'package:flutter/material.dart';

/// Shows the page for the record named by [id].
///
/// Navigation inside the app usually hands the record over as [extra]. Opening
/// a link or refreshing the browser does not, and then it has to be loaded: an
/// edit page without its record is an empty "add" form, and saving that would
/// create a duplicate.
class EntityLoader<T extends Object> extends StatefulWidget {
  const EntityLoader({
    super.key,
    required this.id,
    required this.idOf,
    required this.load,
    required this.builder,
    this.extra,
  });

  final String id;
  final Object? extra;
  final String Function(T entity) idOf;
  final Future<Either<Failure, T?>> Function(String id) load;
  final Widget Function(T entity) builder;

  @override
  State<EntityLoader<T>> createState() => _EntityLoaderState<T>();
}

class _EntityLoaderState<T extends Object> extends State<EntityLoader<T>> {
  T? _entity;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    final extra = widget.extra;
    if (extra is T && widget.idOf(extra) == widget.id) {
      _entity = extra;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    T? entity;
    try {
      final result = await widget.load(widget.id);
      entity = result.fold((failure) {
        log.warning('[Router] Could not load $T: ${failure.message}');
        return null;
      }, (value) => value);
    } catch (e, s) {
      log.severe('[Router] Could not load $T: $e\n$s');
    }
    if (!mounted) return;
    setState(() {
      _entity = entity;
      _failed = entity == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_entity case final entity?) return widget.builder(entity);
    return BridgeScaffold(
      appBar: AppBar(),
      body: Center(
        child: _failed
            ? const Text('This item could not be found.')
            : const BridgeCircularProgressIndicator(),
      ),
    );
  }
}
