import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:things_clone/core/theme/things_theme.dart';
import 'package:things_clone/providers/actions_provider.dart';
import 'package:things_clone/providers/todo_providers.dart';

Future<List<String>?> showTagPickerSheet(
  BuildContext context, {
  required List<String> selectedTagIds,
}) {
  return showModalBottomSheet<List<String>>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _TagPickerSheet(initialSelectedIds: selectedTagIds),
  );
}

class _TagPickerSheet extends ConsumerStatefulWidget {
  final List<String> initialSelectedIds;

  const _TagPickerSheet({required this.initialSelectedIds});

  @override
  ConsumerState<_TagPickerSheet> createState() => _TagPickerSheetState();
}

class _TagPickerSheetState extends ConsumerState<_TagPickerSheet> {
  late Set<String> _selected;
  final TextEditingController _newTagController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _selected = {...widget.initialSelectedIds};
  }

  @override
  void dispose() {
    _newTagController.dispose();
    super.dispose();
  }

  Future<void> _addNewTag() async {
    final name = _newTagController.text.trim();
    if (name.isEmpty) return;
    final id = await ref.read(todoActionsProvider).createTag(name);
    _newTagController.clear();
    setState(() => _selected.add(id));
  }

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    final tags = ref.watch(tagsStreamProvider).value ?? const [];

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 18,
          right: 18,
          top: 10,
          bottom: MediaQuery.of(context).viewInsets.bottom + 18,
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
            Row(
              children: [
                const Icon(
                  CupertinoIcons.tag,
                  size: 19,
                  color: ThingsColors.primaryBlue,
                ),
                const SizedBox(width: 8),
                Text(
                  '标签',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () =>
                      Navigator.of(context).pop(_selected.toList()),
                  child: const Text(
                    '完成',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _newTagController,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _addNewTag(),
                    decoration: InputDecoration(
                      hintText: '输入新标签名称...',
                      isDense: true,
                      filled: true,
                      fillColor: palette.pillBg,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: ThingsColors.primaryBlue,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: _addNewTag,
                  child: const Text('添加'),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (tags.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: Text(
                    '还没有标签，在上方输入即可创建',
                    style: TextStyle(color: palette.textSecondary),
                  ),
                ),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: tags.map((tag) {
                  final isSelected = _selected.contains(tag.id);
                  return FilterChip(
                    label: Text(tag.name),
                    selected: isSelected,
                    selectedColor:
                        ThingsColors.primaryBlue.withValues(alpha: 0.18),
                    checkmarkColor: ThingsColors.primaryBlue,
                    onSelected: (val) {
                      setState(() {
                        if (val) {
                          _selected.add(tag.id);
                        } else {
                          _selected.remove(tag.id);
                        }
                      });
                    },
                  );
                }).toList(),
              ),
          ],
        ),
      ),
    );
  }
}
