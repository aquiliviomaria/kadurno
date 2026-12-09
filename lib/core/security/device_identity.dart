import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

class DeviceIdentity {
  const DeviceIdentity();
  Future<String> load() async {
    const storage = FlutterSecureStorage();
    var id = await storage.read(key: 'kadurno.device.id');
    if (id == null) {
      id = const Uuid().v4();
      await storage.write(key: 'kadurno.device.id', value: id);
    }
    return id;
  }
}
