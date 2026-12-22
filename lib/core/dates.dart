import 'package:intl/intl.dart';

/// All dates in the app are calendar days: local midnight, no time of day.
DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

int daysBetween(DateTime a, DateTime b) => DateTime.utc(
  b.year,
  b.month,
  b.day,
).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

String isoDay(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

DateTime parseDay(String s) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(s);
  if (match == null) throw FormatException('Not a date', s);
  final d = DateTime(
    int.parse(match[1]!),
    int.parse(match[2]!),
    int.parse(match[3]!),
  );
  if (isoDay(d) != s) throw FormatException('Not a real date', s);
  return d;
}

/// [day] in the given month, or the month's last day when it is shorter.
/// [month] may be out of range (0 or 13), as in the DateTime constructor.
DateTime clampedDay(int year, int month, int day) {
  final last = DateTime(year, month + 1, 0);
  return DateTime(last.year, last.month, day > last.day ? last.day : day);
}

String friendlyDay(DateTime d, DateTime today) =>
    switch (daysBetween(d, today)) {
      0 => 'Today',
      1 => 'Yesterday',
      -1 => 'Tomorrow',
      _ =>
        d.year == today.year
            ? DateFormat('EEE, d MMM').format(d)
            : DateFormat('d MMM yyyy').format(d),
    };

String shortDay(DateTime d) => DateFormat('d MMM').format(d);
String longDay(DateTime d) => DateFormat('d MMM yyyy').format(d);
String monthName(DateTime d) => DateFormat('MMMM yyyy').format(d);

/// A run of days, both ends included.
class Period {
  const Period(this.start, this.end);

  final DateTime start;
  final DateTime end;

  bool contains(DateTime d) => !d.isBefore(start) && !d.isAfter(end);
  int get days => daysBetween(start, end) + 1;

  @override
  String toString() => start.year == end.year
      ? '${shortDay(start)} to ${longDay(end)}'
      : '${longDay(start)} to ${longDay(end)}';
}

/// The month holding [day], or one [back] months earlier, for people whose
/// month begins on payday rather than the 1st. [startDay] is at most 28.
Period moneyMonth(DateTime day, {int startDay = 1, int back = 0}) {
  final shift = (day.day < startDay ? 1 : 0) + back;
  return Period(
    DateTime(day.year, day.month - shift, startDay),
    DateTime(day.year, day.month - shift + 1, startDay - 1),
  );
}

/// The calendar month most of [p] falls in.
DateTime mainMonth(Period p) => p.start.day > 15
    ? DateTime(p.end.year, p.end.month)
    : DateTime(p.start.year, p.start.month);

String monthLabel(Period p) => p.start.day == 1 ? monthName(p.start) : '$p';
