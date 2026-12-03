import 'package:supabase_flutter/supabase_flutter.dart';

import '../../config/supabase_config.dart';
import 'admin_inbox_repository.dart';
import 'admin_inbox_repository_mock.dart';
import 'admin_inbox_repository_supabase.dart';

AdminInboxRepository? _override;
AdminInboxRepositoryMock? _mockSingleton;

/// Override test / demo.
void setAdminInboxRepositoryOverride(AdminInboxRepository? repo) {
  _override = repo;
}

AdminInboxRepository get adminInboxRepository {
  if (_override != null) return _override!;
  if (SupabaseConfig.isConfigured) {
    return AdminInboxRepositorySupabase(Supabase.instance.client);
  }
  return _mockSingleton ??= AdminInboxRepositoryMock();
}
