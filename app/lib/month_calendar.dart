import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

const _ink = Color(0xFF39343A);
const _peach = Color(0xFFD17F66);

/// Monday-first month grid. Each in-month day shows that day's expense and income.
class MonthCalendar extends StatelessWidget {
  const MonthCalendar({
    super.key,
    required this.month,
    required this.selectedDay,
    required this.entries,
    required this.onDaySelected,
    DateTime? today,
  }) : today = today ?? selectedDay;

  final DateTime month;
  final DateTime selectedDay;
  final DateTime today;
  final List<Map<String, dynamic>> entries;
  final ValueChanged<DateTime> onDaySelected;

  @override
  Widget build(BuildContext context) {
    final year = month.year;
    final mon = month.month;
    final first = DateTime(year, mon, 1);
    final days = DateUtils.getDaysInMonth(year, mon);
    final leading = first.weekday - 1;
    final cellCount = leading + days + (7 - (leading + days) % 7) % 7;
    final totals = _totalsForMonth(entries, year, mon);

    return Card(
      color: Colors.white,
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
        child: Column(children: [
          Row(
            children: [
              for (final label in const ['一', '二', '三', '四', '五', '六', '日'])
                Expanded(
                  child: Center(
                    child: Text(label,
                        style: TextStyle(
                            fontSize: 12,
                            color: label == '六' || label == '日'
                                ? _peach
                                : Colors.black45)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: cellCount,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisExtent: 62,
            ),
            itemBuilder: (context, index) {
              final date = DateTime(year, mon, 1 - leading + index);
              final inMonth = date.month == mon;
              final key = DateFormat('yyyy-MM-dd').format(date);
              final total = totals[key];
              return _DayCell(
                date: date,
                inMonth: inMonth,
                expense: total?.expense ?? 0,
                income: total?.income ?? 0,
                selected: inMonth && DateUtils.isSameDay(date, selectedDay),
                isToday: inMonth && DateUtils.isSameDay(date, today),
                onTap: inMonth
                    ? () =>
                        onDaySelected(DateTime(date.year, date.month, date.day))
                    : null,
              );
            },
          ),
          const SizedBox(height: 4),
          const Text('点某一天查看当天记录',
              style: TextStyle(fontSize: 12, color: Colors.black45)),
        ]),
      ),
    );
  }
}

class _DayTotal {
  int expense = 0;
  int income = 0;
}

Map<String, _DayTotal> _totalsForMonth(
    List<Map<String, dynamic>> entries, int year, int month) {
  final prefix = DateFormat('yyyy-MM').format(DateTime(year, month));
  final totals = <String, _DayTotal>{};
  for (final entry in entries) {
    if (entry['deleted_at'] != null) continue;
    final date = entry['date'] as String?;
    if (date == null || !date.startsWith(prefix)) continue;
    final total = totals.putIfAbsent(date, _DayTotal.new);
    final amount = (entry['amount'] as num).toInt();
    if (entry['type'] == 'income') {
      total.income += amount;
    } else {
      total.expense += amount;
    }
  }
  return totals;
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.date,
    required this.inMonth,
    required this.expense,
    required this.income,
    required this.selected,
    required this.isToday,
    required this.onTap,
  });

  final DateTime date;
  final bool inMonth;
  final int expense;
  final int income;
  final bool selected;
  final bool isToday;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dayColor = !inMonth
        ? Colors.black26
        : selected
            ? Colors.white
            : _ink;
    return Padding(
      padding: const EdgeInsets.all(2),
      child: Material(
        color: selected
            ? _peach
            : (isToday ? const Color(0xFFFFF0E9) : Colors.transparent),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('${date.day}',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: isToday || selected
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: dayColor)),
              SizedBox(
                height: 12,
                child: expense > 0
                    ? Text('−${_compactYuan(expense)}',
                        maxLines: 1,
                        overflow: TextOverflow.clip,
                        style: TextStyle(
                            fontSize: 9,
                            height: 1.1,
                            color: selected ? Colors.white : _peach))
                    : null,
              ),
              SizedBox(
                height: 12,
                child: income > 0
                    ? Text('+${_compactYuan(income)}',
                        maxLines: 1,
                        overflow: TextOverflow.clip,
                        style: TextStyle(
                            fontSize: 9,
                            height: 1.1,
                            color: selected
                                ? Colors.white
                                : const Color(0xFF3E8F5A)))
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _compactYuan(int cents) {
  final yuan = cents / 100;
  if (yuan >= 10000) {
    final wan = yuan / 10000;
    final digits = wan >= 10 ? 0 : 1;
    var text = wan.toStringAsFixed(digits);
    if (text.endsWith('.0')) text = text.substring(0, text.length - 2);
    return '$text万';
  }
  if (yuan >= 1000) return yuan.toStringAsFixed(0);
  if (cents % 100 == 0) return yuan.toStringAsFixed(0);
  if (cents % 10 == 0) return yuan.toStringAsFixed(1);
  return yuan.toStringAsFixed(2);
}
