import '../../../core/services/database/app_database.dart';

class TimeEntryWithSegments {
  final TimeEntry entry;
  final List<TimeEntrySegment> segments;

  const TimeEntryWithSegments({required this.entry, required this.segments});
}
