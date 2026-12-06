import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/customer.dart';
import '../domain/customer_repository.dart';

/// Session-only drafts survive a record switch or a failed save. They never
/// replace the authoritative repository and are flushed before maintenance.
final customerNoteDraftsProvider = Provider(
  (ref) => <String, CustomerNoteDraft>{},
);

class CustomerNoteDraft {
  CustomerNoteDraft({
    required this.repository,
    required this.customerId,
    this.saved,
  }) : text = saved?.content ?? '';
  final CustomerRepository repository;
  final String customerId;
  CustomerNote? saved;
  String text;
  Object? error;
  int readers = 0;
  Future<void>? _flight;
  void Function(CustomerNote)? onCreated;
  bool get dirty => text.trim() != (saved?.content ?? '');
  Future<void> flush() =>
      _flight ??= _save().whenComplete(() => _flight = null);
  Future<void> _save() async {
    error = null;
    try {
      while (dirty) {
        final value = text.trim();
        if (saved == null) {
          if (value.isEmpty) return;
          saved = await repository.addNote(customerId, content: value);
          onCreated?.call(saved!);
        } else {
          final next = saved!.copyWith(content: value);
          await repository.saveNote(next);
          saved = next.copyWith(version: next.version + 1);
        }
      }
    } catch (e) {
      error = e;
      rethrow;
    }
  }
}
