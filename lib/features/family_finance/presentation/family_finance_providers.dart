import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../tasks/presentation/task_providers.dart';
import '../data/family_finance_repository.dart';
import '../domain/family_finance.dart';

final familyFinanceRepositoryProvider = Provider<FamilyFinanceRepository>(
  (ref) => FamilyFinanceRepository(ref.watch(databaseProvider)),
);
final familyFinanceBookProvider = StreamProvider.autoDispose<FamilyBook>(
  (ref) => ref.watch(familyFinanceRepositoryProvider).watchBook(),
);
