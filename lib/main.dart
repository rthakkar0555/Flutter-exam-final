import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _loggedInUserId = 'STU-001';
const _equipmentOptions = [
  'Microscope',
  '3D Printer',
  'Spectrometer',
  'Oscilloscope',
  'Soldering Station',
  'Robotics Kit',
];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
  final database = BookingDatabase();
  runApp(MyApp(database: database));
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, required this.database});

  final BookingDatabase database;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => BookingController(database)..initialize(),
      child: MaterialApp(
        title: 'Lab Resources',
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
          useMaterial3: true,
        ),
        home: const HomeShell(),
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  final _pages = const [
    CalendarViewPage(),
    NewBookingPage(),
    ApprovalDashboardPage(),
  ];

  final _titles = const [
    'Calendar View',
    'New Booking',
    'Approvals',
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_index]),
      ),
      body: IndexedStack(
        index: _index,
        children: _pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.calendar_today_outlined),
            label: 'Calendar',
          ),
          NavigationDestination(
            icon: Icon(Icons.add_circle_outline),
            label: 'New',
          ),
          NavigationDestination(
            icon: Icon(Icons.admin_panel_settings_outlined),
            label: 'Approvals',
          ),
        ],
        onDestinationSelected: (value) => setState(() => _index = value),
      ),
    );
  }
}

class CalendarViewPage extends StatelessWidget {
  const CalendarViewPage({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<BookingController>();
    return RefreshIndicator(
      onRefresh: controller.loadBookings,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          NextBookingCard(
            booking: controller.nextBookingFor(_loggedInUserId),
          ),
          const SizedBox(height: 16),
          FilterPanel(controller: controller),
          const SizedBox(height: 16),
          if (controller.isLoading)
            const Center(child: CircularProgressIndicator())
          else if (controller.bookings.isEmpty)
            const EmptyState()
          else
            BookingList(bookings: controller.bookings),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class FilterPanel extends StatefulWidget {
  const FilterPanel({super.key, required this.controller});

  final BookingController controller;

  @override
  State<FilterPanel> createState() => _FilterPanelState();
}

class _FilterPanelState extends State<FilterPanel> {
  late final TextEditingController _searchController;
  late final TextEditingController _requesterController;

  BookingController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: controller.searchTerm);
    _requesterController = TextEditingController(text: controller.requesterFilter);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _requesterController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _searchController,
              decoration: const InputDecoration(
                labelText: 'Search by lab or equipment',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: controller.updateSearchTerm,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: controller.filterDate ?? DateTime.now(),
                        firstDate: DateTime.now().subtract(const Duration(days: 365)),
                        lastDate: DateTime.now().add(const Duration(days: 365)),
                      );
                      controller.updateFilterDate(picked);
                    },
                    icon: const Icon(Icons.calendar_month),
                    label: Text(
                      controller.filterDate == null
                          ? 'Any date'
                          : DateFormat('EEE, d MMM').format(controller.filterDate!),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<BookingStatus?>(
                    decoration: const InputDecoration(
                      labelText: 'Status',
                      border: OutlineInputBorder(),
                    ),
                    value: controller.filterStatus,
                    items: [
                      const DropdownMenuItem<BookingStatus?>(
                        value: null,
                        child: Text('Any status'),
                      ),
                      ...BookingStatus.values.map(
                        (status) => DropdownMenuItem<BookingStatus?>(
                          value: status,
                          child: Text(status.label),
                        ),
                      ),
                    ],
                    onChanged: controller.updateFilterStatus,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _requesterController,
              decoration: const InputDecoration(
                labelText: 'Filter by requester',
                prefixIcon: Icon(Icons.badge_outlined),
              ),
              onChanged: controller.updateRequesterFilter,
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () {
                  _searchController.clear();
                  _requesterController.clear();
                  controller.clearFilters();
                },
                child: const Text('Clear filters'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class BookingList extends StatelessWidget {
  const BookingList({super.key, required this.bookings});

  final List<Booking> bookings;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: bookings.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final booking = bookings[index];
        return BookingCard(booking: booking);
      },
    );
  }
}

class BookingCard extends StatelessWidget {
  const BookingCard({super.key, required this.booking});

  final Booking booking;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: booking.id == null
          ? null
          : () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => BookingDetailPage(bookingId: booking.id!),
                ),
              ),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      booking.labName,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  StatusChip(status: booking.status),
                ],
              ),
              const SizedBox(height: 8),
              Text('${booking.equipment} • ${booking.dateLabel}'),
              const SizedBox(height: 4),
              Text(
                booking.timeRangeLabel,
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 4),
              Text('Requester: ${booking.requesterId}'),
            ],
          ),
        ),
      ),
    );
  }
}

class BookingDetailPage extends StatelessWidget {
  const BookingDetailPage({super.key, required this.bookingId});

  final int bookingId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Booking Details')),
      body: Consumer<BookingController>(
        builder: (context, controller, _) {
          final booking = controller.bookingById(bookingId);
          if (booking == null) {
            return const Center(child: Text('Booking not found'));
          }
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      booking.labName,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    StatusChip(status: booking.status),
                  ],
                ),
                const SizedBox(height: 16),
                DetailRow(title: 'Equipment', value: booking.equipment),
                DetailRow(title: 'Date', value: booking.dateLabel),
                DetailRow(title: 'Time', value: booking.timeRangeLabel),
                DetailRow(title: 'Purpose', value: booking.purpose),
                DetailRow(title: 'Requester', value: booking.requesterId),
                DetailRow(
                  title: 'Supporting doc',
                  value: booking.supportingDoc?.isEmpty ?? true
                      ? 'N/A'
                      : booking.supportingDoc!,
                ),
                const Spacer(),
                ApprovalButtons(booking: booking),
              ],
            ),
          );
        },
      ),
    );
  }
}

class DetailRow extends StatelessWidget {
  const DetailRow({super.key, required this.title, required this.value});

  final String title;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              '$title:',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}

class ApprovalButtons extends StatelessWidget {
  const ApprovalButtons({super.key, required this.booking});

  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final controller = context.read<BookingController>();
    if (booking.status != BookingStatus.pending) {
      return Text(
        'Last updated: ${DateFormat('d MMM, hh:mm a').format(booking.createdAt)}',
        style: const TextStyle(fontStyle: FontStyle.italic),
      );
    }
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            icon: const Icon(Icons.check),
            label: const Text('Approve'),
            onPressed: () => controller.updateStatus(booking.id!, BookingStatus.approved),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            icon: const Icon(Icons.close),
            label: const Text('Reject'),
            onPressed: () => controller.updateStatus(booking.id!, BookingStatus.rejected),
          ),
        ),
      ],
    );
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.status});

  final BookingStatus status;

  @override
  Widget build(BuildContext context) {
    return Chip(
      label: Text(status.label),
      backgroundColor: status.color.withOpacity(.2),
      labelStyle: TextStyle(color: status.color, fontWeight: FontWeight.w600),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(32),
      child: Center(
        child: Text('No bookings match your filters yet.'),
      ),
    );
  }
}

class NextBookingCard extends StatelessWidget {
  const NextBookingCard({super.key, required this.booking});

  final Booking? booking;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.indigo.shade50,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: booking == null
            ? const Text('No upcoming bookings for you.')
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Next booking (${booking!.labName})',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text('${booking!.equipment} • ${booking!.dateLabel}'),
                  const SizedBox(height: 4),
                  Text(booking!.timeRangeLabel),
                  const SizedBox(height: 12),
                  NextBookingCountdown(target: booking!.startTime),
                ],
              ),
      ),
    );
  }
}

class NextBookingCountdown extends StatefulWidget {
  const NextBookingCountdown({super.key, required this.target});

  final DateTime target;

  @override
  State<NextBookingCountdown> createState() => _NextBookingCountdownState();
}

class _NextBookingCountdownState extends State<NextBookingCountdown> {
  late Duration _remaining;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _remaining = widget.target.difference(DateTime.now());
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant NextBookingCountdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.target != widget.target) {
      _remaining = widget.target.difference(DateTime.now());
      _startTimer();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_remaining.isNegative) {
      return const Text('Happening now');
    }
    final hours = _remaining.inHours;
    final minutes = _remaining.inMinutes % 60;
    final seconds = _remaining.inSeconds % 60;
    return Text('Starts in ${hours}h ${minutes}m ${seconds}s');
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final diff = widget.target.difference(DateTime.now());
      if (!mounted) return;
      setState(() => _remaining = diff);
    });
  }
}

class NewBookingPage extends StatefulWidget {
  const NewBookingPage({super.key});

  @override
  State<NewBookingPage> createState() => _NewBookingPageState();
}

class _NewBookingPageState extends State<NewBookingPage> {
  final _formKey = GlobalKey<FormState>();
  final _labController = TextEditingController();
  final _purposeController = TextEditingController();
  final _requesterController = TextEditingController(text: _loggedInUserId);
  final _docController = TextEditingController();

  String? _equipment;
  DateTime? _date;
  TimeOfDay? _startTime;
  TimeOfDay? _endTime;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _labController.dispose();
    _purposeController.dispose();
    _requesterController.dispose();
    _docController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(() => _date = picked);
    }
  }

  Future<void> _pickTime({required bool isStart}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );
    if (picked != null) {
      setState(() {
        if (isStart) {
          _startTime = picked;
        } else {
          _endTime = picked;
        }
      });
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_date == null || _startTime == null || _endTime == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choose date, start time and end time.')),
      );
      return;
    }
    final start = DateTime(
      _date!.year,
      _date!.month,
      _date!.day,
      _startTime!.hour,
      _startTime!.minute,
    );
    final end = DateTime(
      _date!.year,
      _date!.month,
      _date!.day,
      _endTime!.hour,
      _endTime!.minute,
    );
    if (!end.isAfter(start)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('End time must be after start time.')),
      );
      return;
    }
    setState(() => _isSubmitting = true);
    final booking = Booking(
      labName: _labController.text.trim(),
      equipment: _equipment!,
      startTime: start,
      endTime: end,
      purpose: _purposeController.text.trim(),
      requesterId: _requesterController.text.trim(),
      supportingDoc: _docController.text.trim(),
      status: BookingStatus.pending,
      createdAt: DateTime.now(),
    );
    final controller = context.read<BookingController>();
    final conflictMessage = await controller.createBooking(booking);
    setState(() => _isSubmitting = false);
    if (conflictMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(conflictMessage)),
      );
      return;
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Booking submitted for approval.')),
      );
    }
    _formKey.currentState!.reset();
    _labController.clear();
    _purposeController.clear();
    _requesterController.text = _loggedInUserId;
    _docController.clear();
    setState(() {
      _equipment = null;
      _date = null;
      _startTime = null;
      _endTime = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Form(
        key: _formKey,
        child: Column(
          children: [
            TextFormField(
              controller: _labController,
              decoration: const InputDecoration(labelText: 'Lab name'),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Enter lab name';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              decoration: const InputDecoration(labelText: 'Equipment'),
              items: _equipmentOptions
                  .map(
                    (item) => DropdownMenuItem(
                      value: item,
                      child: Text(item),
                    ),
                  )
                  .toList(),
              value: _equipment,
              onChanged: (value) => setState(() => _equipment = value),
              validator: (value) => value == null ? 'Select equipment' : null,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _pickDate,
                    child: Text(
                      _date == null
                          ? 'Pick date'
                          : DateFormat('EEE, d MMM').format(_date!),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _pickTime(isStart: true),
                    child: Text(
                      _startTime == null
                          ? 'Start time'
                          : _startTime!.format(context),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _pickTime(isStart: false),
                    child: Text(
                      _endTime == null ? 'End time' : _endTime!.format(context),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _purposeController,
              decoration: const InputDecoration(labelText: 'Purpose'),
              minLines: 2,
              maxLines: 4,
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Enter purpose';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _requesterController,
              decoration: const InputDecoration(labelText: 'Requester (ID)'),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Enter requester';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _docController,
              decoration: const InputDecoration(
                labelText: 'Supporting doc (link or note)',
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _isSubmitting ? null : _submit,
                child: _isSubmitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Submit booking'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ApprovalDashboardPage extends StatelessWidget {
  const ApprovalDashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<BookingController>(
      builder: (context, controller, _) {
        final pending = controller.pendingBookings;
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.file_download_outlined),
                  label: const Text('Export CSV'),
                  onPressed: () async {
                    final file = await controller.exportAsCsv();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Saved to ${file.path}'),
                        ),
                      );
                    }
                  },
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: pending.isEmpty
                    ? const Center(child: Text('No pending bookings'))
                    : ListView.separated(
                        itemCount: pending.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final booking = pending[index];
                          return Card(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    booking.labName,
                                    style: Theme.of(context).textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 4),
                                  Text('${booking.equipment} • ${booking.dateLabel}'),
                                  Text(booking.timeRangeLabel),
                                  Text('Requester: ${booking.requesterId}'),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: ElevatedButton(
                                          onPressed: () => controller.updateStatus(
                                            booking.id!,
                                            BookingStatus.approved,
                                          ),
                                          child: const Text('Approve'),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: OutlinedButton(
                                          onPressed: () => controller.updateStatus(
                                            booking.id!,
                                            BookingStatus.rejected,
                                          ),
                                          child: const Text('Reject'),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

enum BookingStatus { pending, approved, rejected }

extension BookingStatusX on BookingStatus {
  String get label {
    switch (this) {
      case BookingStatus.pending:
        return 'Pending';
      case BookingStatus.approved:
        return 'Approved';
      case BookingStatus.rejected:
        return 'Rejected';
    }
  }

  Color get color {
    switch (this) {
      case BookingStatus.pending:
        return Colors.orange;
      case BookingStatus.approved:
        return Colors.green;
      case BookingStatus.rejected:
        return Colors.red;
    }
  }
}

class Booking {
  Booking({
    this.id,
    required this.labName,
    required this.equipment,
    required this.startTime,
    required this.endTime,
    required this.purpose,
    required this.requesterId,
    this.supportingDoc,
    required this.status,
    required this.createdAt,
  });

  final int? id;
  final String labName;
  final String equipment;
  final DateTime startTime;
  final DateTime endTime;
  final String purpose;
  final String requesterId;
  final String? supportingDoc;
  final BookingStatus status;
  final DateTime createdAt;

  String get dateLabel => DateFormat('EEE, d MMM').format(startTime);

  String get timeRangeLabel =>
      '${DateFormat('hh:mm a').format(startTime)} - ${DateFormat('hh:mm a').format(endTime)}';

  Booking copyWith({
    int? id,
    BookingStatus? status,
  }) {
    return Booking(
      id: id ?? this.id,
      labName: labName,
      equipment: equipment,
      startTime: startTime,
      endTime: endTime,
      purpose: purpose,
      requesterId: requesterId,
      supportingDoc: supportingDoc,
      status: status ?? this.status,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'lab_name': labName,
        'equipment': equipment,
        'start_time': startTime.toIso8601String(),
        'end_time': endTime.toIso8601String(),
        'purpose': purpose,
        'requester': requesterId,
        'supporting_doc': supportingDoc ?? '',
        'status': status.name,
        'created_at': createdAt.toIso8601String(),
      };

  factory Booking.fromMap(Map<String, dynamic> map) {
    return Booking(
      id: map['id'] as int?,
      labName: map['lab_name'] as String,
      equipment: map['equipment'] as String,
      startTime: DateTime.parse(map['start_time'] as String),
      endTime: DateTime.parse(map['end_time'] as String),
      purpose: map['purpose'] as String,
      requesterId: map['requester'] as String,
      supportingDoc: (map['supporting_doc'] as String?) ?? '',
      status: BookingStatus.values.firstWhere(
        (status) => status.name == map['status'],
        orElse: () => BookingStatus.pending,
      ),
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}

class BookingDatabase {
  BookingDatabase();

  static const _dbName = 'lab_bookings.db';
  static const _table = 'bookings';

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, _dbName);
    _db = await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $_table(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            lab_name TEXT,
            equipment TEXT,
            start_time TEXT,
            end_time TEXT,
            purpose TEXT,
            requester TEXT,
            supporting_doc TEXT,
            status TEXT,
            created_at TEXT
          )
        ''');
      },
    );
    return _db!;
  }

  Future<List<Booking>> fetchBookings() async {
    final db = await database;
    final result = await db.query(_table, orderBy: 'start_time ASC');
    return result.map(Booking.fromMap).toList();
  }

  Future<int> insertBooking(Booking booking) async {
    final db = await database;
    return db.insert(_table, booking.toMap());
  }

  Future<void> updateStatus(int id, BookingStatus status) async {
    final db = await database;
    await db.update(
      _table,
      {'status': status.name},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<Booking?> findConflict(Booking booking) async {
    final db = await database;
    final result = await db.query(
      _table,
      where:
          '(lab_name = ? OR equipment = ?) AND status != ? AND NOT (? <= start_time OR ? >= end_time)',
      whereArgs: [
        booking.labName,
        booking.equipment,
        BookingStatus.rejected.name,
        booking.endTime.toIso8601String(),
        booking.startTime.toIso8601String(),
      ],
      orderBy: 'start_time ASC',
      limit: 1,
    );
    if (result.isEmpty) return null;
    return Booking.fromMap(result.first);
  }

  Future<File> exportCsv() async {
    final bookings = await fetchBookings();
    final buffer = StringBuffer()
      ..writeln(
        'Lab,Equipment,Date,Start,End,Purpose,Requester,Status,Supporting Doc',
      );
    for (final booking in bookings) {
      buffer.writeln([
        booking.labName,
        booking.equipment,
        DateFormat('yyyy-MM-dd').format(booking.startTime),
        DateFormat('HH:mm').format(booking.startTime),
        DateFormat('HH:mm').format(booking.endTime),
        booking.purpose.replaceAll(',', ';'),
        booking.requesterId,
        booking.status.label,
        (booking.supportingDoc ?? '').replaceAll(',', ';'),
      ].join(','));
    }
    final directory = await getApplicationDocumentsDirectory();
    final file = File(
      p.join(
        directory.path,
        'lab_bookings_${DateTime.now().millisecondsSinceEpoch}.csv',
      ),
    );
    return file.writeAsString(buffer.toString());
  }
}

class BookingController extends ChangeNotifier {
  BookingController(this._database);

  final BookingDatabase _database;

  final List<Booking> _allBookings = [];
  final List<Booking> _visibleBookings = [];

  bool _isLoading = true;
  String _searchTerm = '';
  DateTime? _filterDate;
  BookingStatus? _filterStatus;
  String _requesterFilter = '';

  bool get isLoading => _isLoading;
  List<Booking> get bookings => List.unmodifiable(_visibleBookings);
  DateTime? get filterDate => _filterDate;
  BookingStatus? get filterStatus => _filterStatus;
  String get searchTerm => _searchTerm;
  String get requesterFilter => _requesterFilter;

  Future<void> initialize() async {
    await loadBookings();
  }

  Future<void> loadBookings() async {
    _isLoading = true;
    notifyListeners();
    _allBookings
      ..clear()
      ..addAll(await _database.fetchBookings());
    _isLoading = false;
    _applyFilters();
  }

  Future<String?> createBooking(Booking booking) async {
    final conflict = await _database.findConflict(booking);
    if (conflict != null) {
      return 'Conflicts with ${conflict.labName} (${DateFormat('hh:mm a').format(conflict.startTime)})';
    }
    final id = await _database.insertBooking(booking);
    _allBookings.add(booking.copyWith(id: id));
    _applyFilters();
    return null;
  }

  Future<void> updateStatus(int id, BookingStatus status) async {
    await _database.updateStatus(id, status);
    final index = _allBookings.indexWhere((booking) => booking.id == id);
    if (index != -1) {
      final updated = _allBookings[index].copyWith(status: status);
      _allBookings[index] = updated;
    }
    _applyFilters();
  }

  Future<File> exportAsCsv() => _database.exportCsv();

  List<Booking> get pendingBookings => _allBookings
      .where((booking) => booking.status == BookingStatus.pending)
      .toList()
    ..sort((a, b) => a.startTime.compareTo(b.startTime));

  Booking? nextBookingFor(String requesterId) {
    final now = DateTime.now();
    final upcoming = _allBookings
        .where(
          (booking) =>
              booking.requesterId == requesterId &&
              booking.startTime.isAfter(now) &&
              booking.status != BookingStatus.rejected,
        )
        .toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
    return upcoming.isEmpty ? null : upcoming.first;
  }

  Booking? bookingById(int id) {
    try {
      return _allBookings.firstWhere((booking) => booking.id == id);
    } catch (_) {
      return null;
    }
  }

  void updateSearchTerm(String value) {
    _searchTerm = value;
    _applyFilters();
  }

  void updateFilterDate(DateTime? value) {
    _filterDate = value;
    _applyFilters();
  }

  void updateFilterStatus(BookingStatus? value) {
    _filterStatus = value;
    _applyFilters();
  }

  void updateRequesterFilter(String value) {
    _requesterFilter = value;
    _applyFilters();
  }

  void clearFilters() {
    _searchTerm = '';
    _filterDate = null;
    _filterStatus = null;
    _requesterFilter = '';
    _applyFilters();
  }

  void _applyFilters() {
    final lowerSearch = _searchTerm.trim().toLowerCase();
    final requester = _requesterFilter.trim().toLowerCase();
    _visibleBookings
      ..clear()
      ..addAll(
        _allBookings.where((booking) {
          final matchesSearch = lowerSearch.isEmpty ||
              booking.labName.toLowerCase().contains(lowerSearch) ||
              booking.equipment.toLowerCase().contains(lowerSearch);
          final matchesDate = _filterDate == null ||
              (booking.startTime.year == _filterDate!.year &&
                  booking.startTime.month == _filterDate!.month &&
                  booking.startTime.day == _filterDate!.day);
          final matchesStatus =
              _filterStatus == null || booking.status == _filterStatus;
          final matchesRequester =
              requester.isEmpty || booking.requesterId.toLowerCase().contains(requester);
          return matchesSearch && matchesDate && matchesStatus && matchesRequester;
        }),
      );
    _visibleBookings.sort((a, b) => a.startTime.compareTo(b.startTime));
    notifyListeners();
  }
}
