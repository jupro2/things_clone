import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:things_clone/core/theme/things_theme.dart';
import 'package:things_clone/providers/actions_provider.dart';
import 'package:things_clone/providers/todo_providers.dart';
import 'package:things_clone/ui/widgets/things_icons.dart';

/// Bottom sheet opened by "+ 新建列表" on the Home screen (matches Things 3 iOS).
Future<void> showCreateListSheet(
  BuildContext context, {
  String? preselectedAreaId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _CreateListSheet(preselectedAreaId: preselectedAreaId),
  );
}

class _CreateListSheet extends ConsumerStatefulWidget {
  final String? preselectedAreaId;

  const _CreateListSheet({this.preselectedAreaId});

  @override
  ConsumerState<_CreateListSheet> createState() => _CreateListSheetState();
}

class _CreateListSheetState extends ConsumerState<_CreateListSheet> {
  bool _isArea = false;
  final _titleController = TextEditingController();
  final _notesController = TextEditingController();
  String? _selectedAreaId;

  @override
  void initState() {
    super.initState();
    _selectedAreaId = widget.preselectedAreaId;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) return;

    final actions = ref.read(todoActionsProvider);
    if (_isArea) {
      await actions.createArea(title);
    } else {
      await actions.createProject(
        title: title,
        notes: _notesController.text.trim(),
        areaId: _selectedAreaId,
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    final areas = ref.watch(areasStreamProvider).value ?? const [];

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 18,
          right: 18,
          top: 10,
          bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: palette.divider,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            if (widget.preselectedAreaId == null)
              SizedBox(
                width: double.infinity,
                child: CupertinoSlidingSegmentedControl<bool>(
                  backgroundColor: palette.pillBg,
                  thumbColor: palette.cardBg,
                  groupValue: _isArea,
                  children: const {
                    false: Padding(
                      padding: EdgeInsets.symmetric(vertical: 7),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          ProjectPieChart(progress: 0.35, size: 15),
                          SizedBox(width: 6),
                          Text(
                            '新建项目',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    true: Padding(
                      padding: EdgeInsets.symmetric(vertical: 7),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          AreaBoxIcon(size: 15),
                          SizedBox(width: 6),
                          Text(
                            '新建领域',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  },
                  onValueChanged: (v) {
                    if (v != null) setState(() => _isArea = v);
                  },
                ),
              ),
            const SizedBox(height: 16),
            TextField(
              controller: _titleController,
              autofocus: true,
              textInputAction:
                  _isArea ? TextInputAction.done : TextInputAction.next,
              onSubmitted: (_) {
                if (_isArea) _submit();
              },
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: palette.textPrimary,
              ),
              decoration: InputDecoration(
                hintText: _isArea ? '领域名称（如：个人、工作、健康）' : '项目名称',
                filled: true,
                fillColor: palette.pillBg,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            if (!_isArea) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _notesController,
                maxLines: 2,
                decoration: InputDecoration(
                  hintText: '项目备注（可选）',
                  filled: true,
                  fillColor: palette.pillBg,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              if (areas.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  initialValue: _selectedAreaId,
                  decoration: InputDecoration(
                    labelText: '所属领域（可选）',
                    filled: true,
                    fillColor: palette.pillBg,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('无（独立项目）'),
                    ),
                    ...areas.map(
                      (a) => DropdownMenuItem<String?>(
                        value: a.id,
                        child: Row(
                          children: [
                            const Icon(CupertinoIcons.cube, size: 16),
                            const SizedBox(width: 8),
                            Text(a.title),
                          ],
                        ),
                      ),
                    ),
                  ],
                  onChanged: (v) => setState(() => _selectedAreaId = v),
                ),
              ],
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: ThingsColors.primaryBlue,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _submit,
                child: Text(
                  _isArea ? '创建领域' : '创建项目',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
