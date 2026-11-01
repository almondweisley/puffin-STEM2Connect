//Small date helpers, so the app doesn't need an extra package for formatting

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

DateTime? parseDate(Object? value) => value is String ? DateTime.tryParse(value) : null;

//The backend sends and expects dates as YYYY-MM-DD
String toApiDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

DateTime dateOnly(DateTime date) => DateTime(date.year, date.month, date.day);

//e.g. "Fri 28 Nov"
String formatDay(DateTime date) => '${_weekdays[date.weekday - 1]} ${date.day} ${_months[date.month - 1]}';

//e.g. "3 – 9 Nov" or "28 Nov – 4 Dec"
String formatRange(DateTime start, DateTime end) => start.month == end.month
    ? '${start.day} – ${end.day} ${_months[end.month - 1]}'
    : '${start.day} ${_months[start.month - 1]} – ${end.day} ${_months[end.month - 1]}';

//Whole days from today until [date], negative once it has passed
int daysUntil(DateTime date, {DateTime? now}) {
    final today = now ?? DateTime.now();
    //UTC so a daylight-saving change can't turn a day into 23 hours
    return DateTime.utc(date.year, date.month, date.day)
        .difference(DateTime.utc(today.year, today.month, today.day))
        .inDays;
}

//e.g. "Today", "Tomorrow", "In 12 days", "3 days ago"
String describeDaysLeft(DateTime date) {
    final days = daysUntil(date);
    if (days == 0) return 'Today';
    if (days == 1) return 'Tomorrow';
    if (days > 1) return 'In $days days';
    return days == -1 ? 'Yesterday' : '${-days} days ago';
}
