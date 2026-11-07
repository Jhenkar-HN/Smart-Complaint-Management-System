import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile/services/api_service.dart';
import 'package:mobile/services/photo_service.dart';
import 'package:mobile/services/storage_service.dart';

/// On a phone the server is often unreachable (wrong IP, other Wi-Fi, firewall). These calls used
/// to throw into screens with no handler: a spinner that never stopped, or no message at all.
void main() {
  setUp(() {
    StorageService.useInMemoryForTesting = true;
    ApiService.client = MockClient((_) async => throw http.ClientException('Network unreachable'));
  });

  test('complaint detail returns null instead of throwing', () async {
    expect(await ApiService.getComplaintDetail(1), isNull);
  });

  test('create complaint reports a failure instead of throwing', () async {
    final res = await ApiService.createComplaint(
      roomId: 1,
      category: 'electrical',
      description: 'Fan not working',
      priority: 'low',
    );
    expect(res['success'], isFalse);
    expect(res['error'], contains('Cannot reach the server'));
  });

  test('status, priority, assign and feedback return false instead of throwing', () async {
    expect(await ApiService.updateStatus(1, 'resolved'), isFalse);
    expect(await ApiService.updatePriority(1, 'high'), isFalse);
    expect(await ApiService.assignComplaint(1, 3), isFalse);
    expect(await ApiService.submitFeedback(complaintId: 1, rating: 5, accept: true), isFalse);
  });

  test('floor, room and asset lists come back empty instead of throwing', () async {
    expect(await ApiService.getFloors(1), isEmpty);
    expect(await ApiService.getRooms(1), isEmpty);
    expect(await ApiService.getAssets(1), isEmpty);
  });

  test('a server that never answers fails at the time limit instead of hanging', () async {
    final neverAnswers = MockClient((_) => Completer<http.Response>().future);
    ApiService.client = TimeoutClient(neverAnswers, timeout: const Duration(milliseconds: 50));

    expect(await ApiService.updateStatus(1, 'resolved'), isFalse);
    expect(await ApiService.getComplaintDetail(1), isNull);
  });

  test('both photo pickers resize, so phone photos stay under the upload limit', () async {
    final picker = _RecordingPicker();

    await pickComplaintPhoto(picker, ImageSource.gallery);

    expect(picker.source, ImageSource.gallery);
    expect(picker.maxWidth, 1600);
    expect(picker.maxHeight, 1600);
    expect(picker.imageQuality, 85);
  });
}

class _RecordingPicker extends ImagePicker {
  ImageSource? source;
  double? maxWidth;
  double? maxHeight;
  int? imageQuality;

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    this.source = source;
    this.maxWidth = maxWidth;
    this.maxHeight = maxHeight;
    this.imageQuality = imageQuality;
    return null;
  }
}
