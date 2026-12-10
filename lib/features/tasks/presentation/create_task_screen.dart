import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/app_background.dart';
import 'package:time_tracker/features/tasks/data/task_providers.dart';
import 'task_controller.dart';

class CreateTaskScreen extends ConsumerStatefulWidget {
  const CreateTaskScreen({super.key});

  @override
  ConsumerState<CreateTaskScreen> createState() => _CreateTaskScreenState();
}

class _CreateTaskScreenState extends ConsumerState<CreateTaskScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _hoursController = TextEditingController();
  final _minutesController = TextEditingController();

  static const _categories = [
    ('Work', 'work', Icons.work_outline_rounded),
    ('Personal', 'personal', Icons.person_outline_rounded),
    ('Study', 'study', Icons.school_outlined),
    ('Health', 'health', Icons.favorite_outline_rounded),
    ('Other', 'other', Icons.more_horiz_rounded),
  ];

  static const _colors = [
    Color(0xFF7143AC),
    Color(0xFF4285F4),
    Color(0xFF14B8A6),
    Color(0xFF22A06B),
    Color(0xFFF59E0B),
    Color(0xFFEF6474),
    Color(0xFF64748B),
  ];

  String _category = 'work';
  Color _selectedColor = const Color(0xFF7143AC);

  bool _isSaving = false;

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _hoursController.dispose();
    _minutesController.dispose();
    super.dispose();
  }

  int? _getEstimatedDurationSeconds() {
    final hoursText = _hoursController.text.trim();
    final minutesText = _minutesController.text.trim();

    final hours = int.tryParse(hoursText.isEmpty ? '0' : hoursText);
    final minutes = int.tryParse(minutesText.isEmpty ? '0' : minutesText);

    if (hours == null || minutes == null || hours < 0 || minutes < 0) {
      return null;
    }

    if (minutes > 59) {
      return null;
    }

    final totalSeconds = (hours * 3600) + (minutes * 60);

    return totalSeconds == 0 ? null : totalSeconds;
  }

  String _colorToHex(Color color) {
    return '#${color.toARGB32().toRadixString(16).substring(2).toUpperCase()}';
  }

  Future<void> _createTask() async {
    if (!_formKey.currentState!.validate()) return;

    final hours = int.tryParse(
      _hoursController.text.trim().isEmpty ? '0' : _hoursController.text.trim(),
    );

    final minutes = int.tryParse(
      _minutesController.text.trim().isEmpty
          ? '0'
          : _minutesController.text.trim(),
    );

    if (hours == null ||
        minutes == null ||
        hours < 0 ||
        minutes < 0 ||
        minutes > 59) {
      _showMessage('Enter a valid time estimate.');
      return;
    }

    setState(() => _isSaving = true);

    try {
      await ref
          .read(taskControllerProvider.notifier)
          .createTask(
            name: _nameController.text.trim(),
            description: _descriptionController.text.trim().isEmpty
                ? null
                : _descriptionController.text.trim(),
            category: _category,
            color: _colorToHex(_selectedColor),
            estimatedDurationSeconds: _getEstimatedDurationSeconds(),
          );

      final taskState = ref.read(taskControllerProvider);

      if (taskState.hasError) {
        _showMessage('Could not create task. Please try again.');
        return;
      }

      ref.invalidate(userTasksProvider);

      if (!mounted) return;

      context.pop();
    } catch (error) {
      if (mounted) {
        _showMessage('Something went wrong. Please try again.');
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    // final isDark = Theme.of(context).brightness == Brightness.dark;
    final foreground = Theme.of(context).colorScheme.onSurface;
    final secondary = Theme.of(context).colorScheme.onSurfaceVariant;
    final surface = Theme.of(context).colorScheme.surface;

    return AppBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Column(
            children: [
              _buildHeader(foreground, secondary),
              Expanded(
                child: Form(
                  key: _formKey,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                    children: [
                      _buildIntro(foreground, secondary),
                      const SizedBox(height: 28),

                      _buildSectionLabel('TASK NAME', secondary),
                      const SizedBox(height: 9),
                      TextFormField(
                        controller: _nameController,
                        autofocus: true,
                        textCapitalization: TextCapitalization.sentences,
                        maxLength: 80,
                        decoration: _inputDecoration(
                          hint: 'What are you working on?',
                          icon: Icons.edit_outlined,
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Task name is required.';
                          }
                          return null;
                        },
                      ),

                      const SizedBox(height: 20),

                      _buildSectionLabel('DESCRIPTION', secondary),
                      const SizedBox(height: 9),
                      TextFormField(
                        controller: _descriptionController,
                        textCapitalization: TextCapitalization.sentences,
                        minLines: 3,
                        maxLines: 5,
                        maxLength: 500,
                        decoration: _inputDecoration(
                          hint: 'Add some details about this task...',
                          icon: Icons.notes_rounded,
                          alignIconTop: true,
                        ),
                      ),

                      const SizedBox(height: 20),

                      _buildSectionLabel('PROJECT', secondary),
                      const SizedBox(height: 9),
                      _buildLockedProjectField(foreground, secondary, surface),

                      const SizedBox(height: 20),

                      _buildSectionLabel('CATEGORY', secondary),
                      const SizedBox(height: 9),
                      _buildCategorySelector(foreground, secondary, surface),

                      const SizedBox(height: 22),

                      _buildSectionLabel('TASK COLOR', secondary),
                      const SizedBox(height: 12),
                      _buildColorSelector(),

                      const SizedBox(height: 24),

                      _buildSectionLabel('TIME ESTIMATE', secondary),
                      const SizedBox(height: 9),
                      _buildTimeEstimate(foreground, secondary, surface),

                      const SizedBox(height: 30),

                      SizedBox(
                        height: 54,
                        child: FilledButton(
                          onPressed: _isSaving ? null : _createTask,
                          style: FilledButton.styleFrom(
                            backgroundColor: Theme.of(
                              context,
                            ).colorScheme.primary,
                            foregroundColor: Theme.of(
                              context,
                            ).colorScheme.onPrimary,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          child: _isSaving
                              ? const SizedBox(
                                  width: 21,
                                  height: 21,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.add_rounded, size: 20),
                                    SizedBox(width: 8),
                                    Text(
                                      'Create task',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 15,
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(Color foreground, Color secondary) {
    return SizedBox(
      height: 64,
      child: Row(
        children: [
          SizedBox(
            width: 64,
            child: IconButton(
              onPressed: () => context.pop(),
              tooltip: 'Back',
              icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 23),
            ),
          ),
          const Expanded(
            child: Center(
              child: Text(
                'New Task',
                style: TextStyle(
                  fontSize: 16,
                  letterSpacing: 1.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(width: 64),
        ],
      ),
    );
  }

  Widget _buildIntro(Color foreground, Color secondary) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Create a task',
          style: TextStyle(
            color: foreground,
            fontSize: 27,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.8,
          ),
        ),
        const SizedBox(height: 7),
        Text(
          'Give your work a name and start tracking your time.',
          style: TextStyle(color: secondary, fontSize: 14, height: 1.5),
        ),
      ],
    );
  }

  Widget _buildSectionLabel(String label, Color color) {
    return Text(
      label,
      style: TextStyle(
        color: color,
        fontSize: 12,
        letterSpacing: 1.2,
        fontWeight: FontWeight.w700,
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String hint,
    required IconData icon,
    bool alignIconTop = false,
  }) {
    return InputDecoration(
      hintText: hint,
      prefixIcon: Padding(
        padding: EdgeInsets.only(bottom: alignIconTop ? 48 : 0),
        child: Icon(icon, size: 19),
      ),
      filled: true,
      fillColor: Theme.of(context).colorScheme.surface.withValues(alpha: 0.20),
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(
          color: Theme.of(context).dividerColor.withValues(alpha: 0.35),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(
          color: Theme.of(context).colorScheme.primary,
          width: 1.3,
        ),
      ),
    );
  }

  Widget _buildLockedProjectField(
    Color foreground,
    Color secondary,
    Color surface,
  ) {
    return Material(
      color: surface.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: () => context.push('/upgrade'),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: Theme.of(context).dividerColor.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            children: [
              Icon(Icons.folder_outlined, size: 19, color: secondary),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Add to a project',
                  style: TextStyle(color: secondary, fontSize: 13),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFF7143AC).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: const Text(
                  'PRO',
                  style: TextStyle(
                    color: Color(0xFF7143AC),
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right_rounded, color: secondary, size: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCategorySelector(
    Color foreground,
    Color secondary,
    Color surface,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: surface.withValues(alpha: 0.20),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Theme.of(context).dividerColor.withValues(alpha: 0.35),
        ),
      ),
      child: Wrap(
        spacing: 9,
        runSpacing: 9,
        children: _categories.map((category) {
          final selected = _category == category.$2;

          return InkWell(
            onTap: () {
              setState(() => _category = category.$2);
            },
            borderRadius: BorderRadius.circular(11),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: selected
                    ? Theme.of(
                        context,
                      ).colorScheme.primary.withValues(alpha: 0.12)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(
                  color: selected
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).dividerColor.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    category.$3,
                    size: 16,
                    color: selected
                        ? Theme.of(context).colorScheme.primary
                        : secondary,
                  ),
                  const SizedBox(width: 7),
                  Text(
                    category.$1,
                    style: TextStyle(
                      color: selected ? foreground : secondary,
                      fontSize: 12,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildColorSelector() {
    return Row(
      children: _colors.map((color) {
        final selected = color.toARGB32() == _selectedColor.toARGB32();

        return Padding(
          padding: const EdgeInsets.only(right: 13),
          child: GestureDetector(
            onTap: () {
              setState(() => _selectedColor = color);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 29,
              height: 29,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: selected
                    ? Border.all(
                        color: Theme.of(context).colorScheme.onSurface,
                        width: 2,
                      )
                    : null,
              ),
              child: selected
                  ? const Icon(
                      Icons.check_rounded,
                      color: Colors.white,
                      size: 17,
                    )
                  : null,
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildTimeEstimate(Color foreground, Color secondary, Color surface) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: surface.withValues(alpha: 0.20),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Theme.of(context).dividerColor.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'How long do you expect this task to take?',
            style: TextStyle(color: secondary, fontSize: 12),
          ),
          const SizedBox(height: 13),
          Row(
            children: [
              Expanded(
                child: _DurationInput(
                  controller: _hoursController,
                  label: 'Hours',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _DurationInput(
                  controller: _minutesController,
                  label: 'Minutes',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DurationInput extends StatelessWidget {
  const _DurationInput({required this.controller, required this.label});

  final TextEditingController controller;
  final String label;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      textAlign: TextAlign.center,
      decoration: InputDecoration(
        hintText: '0',
        labelText: label,
        filled: true,
        fillColor: Theme.of(
          context,
        ).colorScheme.surface.withValues(alpha: 0.20),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(vertical: 13),
      ),
    );
  }
}
