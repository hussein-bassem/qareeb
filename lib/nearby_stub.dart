import 'dart:async';

enum SessionState {
  notConnected,
  connecting,
  connected,
}

enum Strategy {
  P2P_CLUSTER,
  P2P_STAR,
  P2P_POINT_TO_POINT,
  Wi_Fi_P2P,
}

class Device {
  String deviceId;
  String deviceName;
  SessionState state = SessionState.notConnected;

  Device(this.deviceId, this.deviceName, int state) {
    switch (state) {
      case 1:
        this.state = SessionState.connecting;
        break;
      case 2:
        this.state = SessionState.connected;
        break;
      default:
        this.state = SessionState.notConnected;
    }
  }

  factory Device.fromJson(dynamic json) {
    return Device(
      json['deviceId']?.toString() ?? '',
      json['deviceName']?.toString() ?? '',
      (json['state'] as num?)?.toInt() ?? 0,
    );
  }
}

class Message {
  final String deviceId;
  final String message;

  Message(this.deviceId, this.message);

  factory Message.fromJson(dynamic json) {
    return Message(
      json['deviceId']?.toString() ?? '',
      json['message']?.toString() ?? '',
    );
  }
}

class NearbyService {
  StreamSubscription stateChangedSubscription({
    required Function(List<Device>) callback,
  }) {
    return const Stream<List<Device>>.empty().listen(callback);
  }

  StreamSubscription dataReceivedSubscription({
    required Function(dynamic) callback,
  }) {
    return const Stream<dynamic>.empty().listen(callback);
  }

  Future<void> init({
    required String serviceType,
    required Strategy strategy,
    String? deviceName,
    required Function callback,
  }) async {
    callback(false);
  }

  Future<void> startAdvertisingPeer({String? deviceName}) async {}

  Future<void> stopAdvertisingPeer() async {}

  Future<void> startBrowsingForPeers() async {}

  Future<void> stopBrowsingForPeers() async {}

  Future<void> invitePeer({
    required String deviceID,
    String? deviceName,
  }) async {}

  Future<void> disconnectPeer({
    required String? deviceID,
  }) async {}

  Future<bool> sendMessage(
    String deviceID,
    String message,
  ) async {
    return false;
  }
}
