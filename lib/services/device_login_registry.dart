import '../config/supabase_config.dart';
import 'device_login_challenge.dart';
import 'device_login_challenge_memory.dart';
import 'device_login_edge_client.dart';

/// Seleziona memory (test/offline) o Edge Functions (Supabase configurato).
DeviceLoginChallengeService createDeviceLoginChallengeService() {
  if (SupabaseConfig.isConfigured) {
    return DeviceLoginEdgeClient();
  }
  return DeviceLoginChallengeMemoryService();
}
