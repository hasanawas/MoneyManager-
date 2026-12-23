import 'package:intl/intl.dart';

/// Amounts are whole numbers of the currency's smallest unit (cents), so
/// adding thousands of them never drifts the way decimals would.
class Currency {
  const Currency(this.code, this.name, this.symbol, [this.decimals = 2]);

  final String code;
  final String name;
  final String symbol;
  final int decimals;

  int get scale => switch (decimals) {
    0 => 1,
    3 => 1000,
    _ => 100,
  };

  /// [minor] in currency [to], at [rate] of its units for one of this one's.
  int convert(int minor, Currency to, double rate) =>
      (minor * rate * to.scale / scale).round();

  static const all = [
    Currency('LKR', 'Sri Lankan rupee', 'Rs'),
    Currency('USD', 'US dollar', r'$'),
    Currency('EUR', 'Euro', '€'),
    Currency('GBP', 'British pound', '£'),
    Currency('INR', 'Indian rupee', '₹'),
    Currency('AED', 'UAE dirham', 'AED'),
    Currency('AUD', 'Australian dollar', r'A$'),
    Currency('BDT', 'Bangladeshi taka', 'Tk'),
    Currency('BHD', 'Bahraini dinar', 'BD', 3),
    Currency('BRL', 'Brazilian real', r'R$'),
    Currency('CAD', 'Canadian dollar', r'C$'),
    Currency('CHF', 'Swiss franc', 'CHF'),
    Currency('CNY', 'Chinese yuan', 'CN¥'),
    Currency('IDR', 'Indonesian rupiah', 'Rp'),
    Currency('JPY', 'Japanese yen', '¥', 0),
    Currency('KRW', 'South Korean won', '₩', 0),
    Currency('KWD', 'Kuwaiti dinar', 'KD', 3),
    Currency('MVR', 'Maldivian rufiyaa', 'Rf'),
    Currency('MYR', 'Malaysian ringgit', 'RM'),
    Currency('NGN', 'Nigerian naira', '₦'),
    Currency('NPR', 'Nepalese rupee', 'NRs'),
    Currency('NZD', 'New Zealand dollar', r'NZ$'),
    Currency('OMR', 'Omani rial', 'OMR', 3),
    Currency('PHP', 'Philippine peso', '₱'),
    Currency('PKR', 'Pakistani rupee', 'PKR'),
    Currency('QAR', 'Qatari riyal', 'QR'),
    Currency('SAR', 'Saudi riyal', 'SAR'),
    Currency('SGD', 'Singapore dollar', r'S$'),
    Currency('THB', 'Thai baht', '฿'),
    Currency('ZAR', 'South African rand', 'R'),
  ];

  static Currency byCode(String code) =>
      all.firstWhere((c) => c.code == code, orElse: () => all.first);

  /// The number alone, such as `12,500.00`.
  String number(int minor) {
    final digits = NumberFormat('#,##0', 'en_US').format(minor.abs() ~/ scale);
    if (decimals == 0) return digits;
    final rest = (minor.abs() % scale).toString().padLeft(decimals, '0');
    return '$digits.$rest';
  }

  /// With symbol and minus sign, such as `−Rs 12,500.00`.
  String format(int minor, {bool plus = false}) {
    final sign = minor < 0 ? '−' : (plus && minor > 0 ? '+' : '');
    final gap = RegExp(r'[A-Za-z]$').hasMatch(symbol) ? '\u00A0' : '';
    return '$sign$symbol$gap${number(minor)}';
  }

  /// Short form for chart labels, such as `Rs 12.5K`.
  String compact(int minor) {
    final text = NumberFormat.compact(locale: 'en_US')
        .format(minor.abs() / scale);
    final gap = RegExp(r'[A-Za-z]$').hasMatch(symbol) ? '\u00A0' : '';
    return '${minor < 0 ? '−' : ''}$symbol$gap$text';
  }

  /// What to show in an amount field when editing.
  String editable(int minor) {
    if (decimals == 0 || minor % scale == 0) return '${minor ~/ scale}';
    return '${minor ~/ scale}.${(minor % scale).toString().padLeft(decimals, '0')}';
  }

  /// Reads what a person typed. Null when it isn't an amount.
  int? parse(String text) {
    final clean = text.trim().replaceAll(RegExp(r'[,\s]'), '');
    final match = RegExp(r'^(\d{0,12})(?:\.(\d*))?$').firstMatch(clean);
    if (match == null) return null;
    final whole = match[1]!;
    final part = match[2] ?? '';
    if (whole.isEmpty && part.isEmpty) return null;
    if (part.length > decimals) return null;
    return (whole.isEmpty ? 0 : int.parse(whole)) * scale +
        (decimals == 0 ? 0 : int.parse(part.padRight(decimals, '0')));
  }
}
