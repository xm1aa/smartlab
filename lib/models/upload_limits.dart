// Rules for the files a user can upload with a test
class UploadLimits {
  static const maxFiles = 5;
  static const maxBytes = 20 * 1024 * 1024;
  static const extensions = ['pdf', 'jpg', 'jpeg', 'png'];

  // Returns an error message if the file is not allowed, or null if it's ok
  static String? validate(String name, int bytes, int existingCount) {
    if (existingCount >= maxFiles) return 'Choose up to 5 files per test.';
    if (!extensions.contains(name.split('.').last.toLowerCase())) {
      return 'Choose a PDF, JPG, or PNG file.';
    }
    if (bytes == 0) return '$name is empty.';
    if (bytes > maxBytes) return '$name exceeds the 20 MB limit.';
    return null;
  }
}
