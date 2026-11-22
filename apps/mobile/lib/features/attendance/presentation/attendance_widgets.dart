import 'package:flutter/material.dart';
import '../../../core/widgets/workspace_widgets.dart';
import '../domain/attendance_models.dart';

class AttendanceMetrics extends StatelessWidget {
  const AttendanceMetrics({super.key, required this.summary});
  final Json summary;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final columns = bounds.maxWidth > 700 ? 4 : 2;
      final width = (bounds.maxWidth - 8 * (columns - 1)) / columns;
      final metrics = <(String, String)>[
        ('Present', '${summary['present']}'),
        ('Absent', '${summary['absent']}'),
        ('Half day', '${summary['half_day']}'),
        ('Unmarked', '${summary['unmarked']}'),
        ('On leave', 'Not enabled'),
        ('Overtime', minutesLabel(summary['overtime_minutes'] as num?)),
        (
          'Punch-ins / outs',
          '${summary['punch_ins']} / ${summary['punch_outs']}',
        ),
        ('Pending approvals', '${summary['pending']}'),
      ];
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final metric in metrics)
            SizedBox(
              width: width,
              child: ContentCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      metric.$2,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 6),
                    Text(metric.$1),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}

class AttendanceBadge extends StatelessWidget {
  const AttendanceBadge(this.status, {super.key});
  final String status;
  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      'present' => Colors.green,
      'absent' => Colors.red,
      'half_day' => Colors.orange,
      _ => Colors.blueGrey,
    };
    return Chip(
      label: Text(attendanceLabel(status)),
      side: BorderSide.none,
      backgroundColor: color.withValues(alpha: 0.10),
      labelStyle: TextStyle(color: color.shade800),
    );
  }
}
