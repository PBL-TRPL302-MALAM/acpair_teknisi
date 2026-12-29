import 'package:flutter/services.dart';

/// Formatter khusus nomor HP/WhatsApp Indonesia (di sebelah prefix +62):
/// 1. Mengambil hanya karakter angka (0-9).
/// 2. Membuang angka 0 di awal (serta prefix 62 jika ada) agar tidak double 0 setelah +62 (contoh: 0812... -> 812...).
/// 3. Membatasi panjang digit maksimal (default: 13 digit).
/// 4. Memformat otomatis dengan tanda strip '-' (3 digit pertama + '-' + 4 digit berikutnya + '-' + sisa digit, contoh: 812-6616-7086).
/// 5. Menjaga posisi kursor tetap nyaman saat mengetik atau menghapus (termasuk penghapusan mulus saat backspace di tanda strip).
class IndonesianPhoneNumberFormatter extends TextInputFormatter {
  final int maxDigits;

  const IndonesianPhoneNumberFormatter({this.maxDigits = 13});

  /// Membersihkan input menjadi digit murni tanpa 0/62 di awal.
  /// Contoh: "812-6616-7086" -> "81266167086", "0812-6616-7086" -> "81266167086"
  static String clean(String raw) {
    var digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.startsWith('62')) {
      digits = digits.substring(2);
    }
    while (digits.startsWith('0')) {
      digits = digits.substring(1);
    }
    return digits;
  }

  /// Menormalisasi nomor telepon ke format standar nasional "08...".
  /// Contoh: "812-6616-7086" -> "081266167086", "+62 812 6616" -> "08126616"
  static String toNormalized08(String raw) {
    final cleaned = clean(raw);
    if (cleaned.isEmpty) return '';
    return '0$cleaned';
  }

  /// Memformat string mentah menjadi format bertanda strip (contoh: 812-6616-7086).
  static String format(String raw, {int maxDigits = 13}) {
    final digits = clean(raw);
    if (digits.isEmpty) return '';

    final len = digits.length > maxDigits ? maxDigits : digits.length;
    final buffer = StringBuffer();
    for (int i = 0; i < len; i++) {
      if (i == 3 || i == 7) {
        buffer.write('-');
      }
      buffer.write(digits[i]);
    }
    return buffer.toString();
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.isEmpty) {
      return newValue;
    }

    // Deteksi jika pengguna menekan backspace tepat pada tanda strip '-'
    bool deletedHyphen = false;
    int hyphenDeletedOffset = -1;
    if (oldValue.text.length - newValue.text.length == 1 &&
        oldValue.selection.end > 0 &&
        oldValue.text[oldValue.selection.end - 1] == '-') {
      deletedHyphen = true;
      hyphenDeletedOffset = oldValue.selection.end - 1;
    }

    String textToProcess = newValue.text;
    int cursorRaw = newValue.selection.end;

    // Jika user menghapus '-', hapus juga karakter angka sebelum '-' agar tidak macet
    if (deletedHyphen &&
        hyphenDeletedOffset > 0 &&
        hyphenDeletedOffset <= textToProcess.length) {
      final before = textToProcess.substring(0, hyphenDeletedOffset - 1);
      final after = textToProcess.substring(hyphenDeletedOffset);
      textToProcess = before + after;
      cursorRaw = hyphenDeletedOffset - 1;
    }

    // Hitung berapa digit yang ada sebelum posisi kursor pada textToProcess
    int rawDigitsBeforeCursor = 0;
    final int safeCursor = cursorRaw.clamp(0, textToProcess.length);
    for (int i = 0; i < safeCursor; i++) {
      if (RegExp(r'[0-9]').hasMatch(textToProcess[i])) {
        rawDigitsBeforeCursor++;
      }
    }

    // Ekstrak hanya digit angka 0-9
    String allDigits = textToProcess.replaceAll(RegExp(r'[^0-9]'), '');

    // Buang '62' dan '0' di awal agar tidak double 0 setelah prefix +62
    int strippedLeading = 0;
    if (allDigits.startsWith('62')) {
      allDigits = allDigits.substring(2);
      strippedLeading += 2;
    }
    while (allDigits.startsWith('0')) {
      allDigits = allDigits.substring(1);
      strippedLeading += 1;
    }

    // Batasi panjang digit maksimal
    if (allDigits.length > maxDigits) {
      allDigits = allDigits.substring(0, maxDigits);
    }

    // Hitung berapa digit valid yang berada sebelum kursor
    int validDigitsBeforeCursor = rawDigitsBeforeCursor - strippedLeading;
    if (validDigitsBeforeCursor < 0) validDigitsBeforeCursor = 0;
    if (validDigitsBeforeCursor > allDigits.length) {
      validDigitsBeforeCursor = allDigits.length;
    }

    // Format tampilan dengan strip '-' (3 digit - 4 digit - sisa digit)
    final StringBuffer buffer = StringBuffer();
    for (int i = 0; i < allDigits.length; i++) {
      if (i == 3 || i == 7) {
        buffer.write('-');
      }
      buffer.write(allDigits[i]);
    }
    final String formatted = buffer.toString();

    // Hitung posisi kursor baru pada string berformat
    int newSelectionOffset = 0;
    if (validDigitsBeforeCursor > 0) {
      int digitsSeen = 0;
      for (int i = 0; i < formatted.length; i++) {
        if (RegExp(r'[0-9]').hasMatch(formatted[i])) {
          digitsSeen++;
          if (digitsSeen == validDigitsBeforeCursor) {
            newSelectionOffset = i + 1;
            break;
          }
        }
      }
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(
        offset: newSelectionOffset.clamp(0, formatted.length),
      ),
    );
  }
}
