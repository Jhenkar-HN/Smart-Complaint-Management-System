import 'package:image_picker/image_picker.dart';

/// The picker the screens use. Widget tests replace it, as the real one needs the platform.
ImagePicker complaintPhotoPicker = ImagePicker();

/// Picks a complaint photo, resized so a full-resolution phone photo stays under the
/// server's upload limit and uploads quickly over Wi-Fi.
Future<XFile?> pickComplaintPhoto(ImagePicker picker, ImageSource source) {
  return picker.pickImage(
    source: source,
    maxWidth: 1600,
    maxHeight: 1600,
    imageQuality: 85,
  );
}
