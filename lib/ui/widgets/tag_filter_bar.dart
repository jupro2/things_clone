import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:things_clone/core/theme/things_theme.dart';
import 'package:things_clone/data/database/app_database.dart';
import 'package:things_clone/providers/ui_state_providers.dart';

/// Things 3 horizontal pill bar for filtering any list by Tag.
class TagFilterBar extends ConsumerWidget {
  final String scopeKey;
  final List<Tag> availableTags;

  const TagFilterBar({
    super.key,
    required this.scopeKey,
    required this.availableTags,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (availableTags.isEmpty) return const SizedBox.shrink();

    final palette = ThingsPalette.of(context);
    final selectedTagId = ref.watch(tagFilterMapProvider)[scopeKey];

    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
        itemCount: availableTags.length + 1,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, index) {
          if (index == 0) {
            final isSelected = selectedTagId == null;
            return _TagPill(
              label: '全部',
              isSelected: isSelected,
              palette: palette,
              onTap: () => ref
                  .read(tagFilterMapProvider.notifier)
                  .selectTag(scopeKey, null),
            );
          }
          final tag = availableTags[index - 1];
          final isSelected = selectedTagId == tag.id;
          return _TagPill(
            label: tag.name,
            isSelected: isSelected,
            palette: palette,
            onTap: () => ref
                .read(tagFilterMapProvider.notifier)
                .selectTag(scopeKey, isSelected ? null : tag.id),
          );
        },
      ),
    );
  }
}

class _TagPill extends StatelessWidget {
  final String label;
  final bool isSelected;
  final ThingsPalette palette;
  final VoidCallback onTap;

  const _TagPill({
    required this.label,
    required this.isSelected,
    required this.palette,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected ? ThingsColors.primaryBlue : palette.pillBg,
          borderRadius: BorderRadius.circular(14),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            color: isSelected ? Colors.white : palette.textSecondary,
          ),
        ),
      ),
    );
  }
}
