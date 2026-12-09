import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/foundation/foundation_service.dart';

final foundationProvider = Provider<FoundationService>(
  (ref) => throw StateError('Serviço não inicializado.'),
);
