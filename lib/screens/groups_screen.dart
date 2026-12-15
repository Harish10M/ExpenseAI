import '../providers/expense_provider.dart';
import 'allocation_screen.dart';
import '../utils/motion.dart';
import '../utils/transitions.dart';
import 'package:flutter/material.dart';

import 'dart:ui';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/group.dart';
import '../models/split_expense.dart';
import '../models/split_member.dart';
import '../providers/group_provider.dart';
import '../services/group_service.dart';
import '../services/supabase_service.dart';
import '../utils/constants.dart';
import '../utils/formatters.dart';
import 'dart:math' as math;

// ─────────────────────────────────────────────────────────────────────────────
// Groups List Screen
// ─────────────────────────────────────────────────────────────────────────────

class GroupsScreen extends StatefulWidget {
  const GroupsScreen({super.key});

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<GroupProvider>().loadGroups();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text('Groups'),
        actions: [
          IconButton.filledTonal(
            tooltip: 'New group',
            icon: const Icon(Icons.add_rounded),
            onPressed: () => _showCreateGroupSheet(context),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Consumer<GroupProvider>(
        builder: (context, provider, _) {
          if (provider.isLoading) {
            return const Center(
              child: CircularProgressIndicator(
                color: AppColors.primaryStart,
                strokeWidth: 2,
              ),
            );
          }

          if (provider.groups.isEmpty) {
            return _EmptyGroupsState(
              onCreateTap: () => _showCreateGroupSheet(context),
            );
          }

          return ListView.builder(
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 110),
            itemCount: provider.groups.length,
            itemBuilder: (context, index) {
              final group = provider.groups[index];
              return _GroupCard(
                group: group,
                onTap: () {
                  HapticFeedback.selectionClick();
                  Navigator.push(
                    context,
                    sharedAxisRoute(GroupDetailScreen(group: group)),
                  ).then((_) => provider.loadGroups());
                },
                onDelete: () async {
                  HapticFeedback.mediumImpact();
                  await provider.deleteGroup(group.id);
                },
              );
            },
          );
        },
      ),
    );
  }

  void _showCreateGroupSheet(BuildContext context) {
    HapticFeedback.mediumImpact();
    showModalBottomSheet(
      sheetAnimationStyle: AppMotion.sheet(context),
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _CreateGroupSheet(),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Group Card with Frosted Glassmorphism and Stacked Avatars
// ─────────────────────────────────────────────────────────────────────────────

class _GroupCard extends StatelessWidget {
  final Group group;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _GroupCard({
    required this.group,
    required this.onTap,
    required this.onDelete,
  });

  Widget _buildStackedAvatars(List<SplitMember> members) {
    const avatarSize = 26.0;
    const overlap = 10.0;
    final visibleCount = math.min(members.length, 3);

    // Solid gradient pairs per avatar slot
    final gradients = [
      [AppColors.primaryStart, AppColors.primaryEnd],
      [AppColors.primaryEnd, const Color(0xFF10B981)],
      [const Color(0xFFF59E0B), AppColors.primaryStart],
    ];

    final totalWidth =
        visibleCount * (avatarSize - overlap) +
        overlap +
        (members.length > 3 ? avatarSize : 0);

    return SizedBox(
      height: avatarSize,
      width: totalWidth,
      child: Stack(
        children: [
          for (int i = 0; i < visibleCount; i++)
            Positioned(
              left: i * (avatarSize - overlap),
              child: Container(
                width: avatarSize,
                height: avatarSize,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: gradients[i % gradients.length],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: Center(
                  child: Text(
                    members[i].name[0].toUpperCase(),
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          if (members.length > 3)
            Positioned(
              left: 3 * (avatarSize - overlap),
              child: Container(
                width: avatarSize,
                height: avatarSize,
                decoration: BoxDecoration(
                  color: const Color(0xFF374151),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: Center(
                  child: Text(
                    '+${members.length - 3}',
                    style: const TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentUserId = SupabaseService.client.auth.currentUser?.id ?? '';
    final isAdmin = group.isAdmin(currentUserId);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: cs.surface.withValues(alpha: 0.8),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: cs.outline.withValues(alpha: isDark ? 0.2 : 0.1),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.04 : 0.01),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            // Emoji avatar
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: AppColors.primaryStart.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AppColors.primaryStart.withValues(alpha: 0.15),
                ),
              ),
              child: Center(
                child: Text(
                  group.emoji ?? '👥',
                  style: const TextStyle(fontSize: 24),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    group.name,
                    style: TextStyle(
                      fontWeight: FontWeight.w500,
                      fontSize: 16,
                      color: cs.onSurface,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      _buildStackedAvatars(group.members),
                      const SizedBox(width: 8),
                      Text(
                        '${group.members.length} members',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurface.withValues(alpha: 0.45),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (isAdmin)
              IconButton(
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  size: 20,
                  color: Colors.redAccent,
                ),
                onPressed: () {
                  showDialog(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text(
                        'Delete Group?',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      content: const Text(
                        'Are you sure you want to delete this group? All shared expenses will be removed.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('Cancel'),
                        ),
                        TextButton(
                          onPressed: () {
                            Navigator.pop(ctx);
                            onDelete();
                          },
                          child: const Text(
                            'Delete',
                            style: TextStyle(color: Colors.redAccent),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Empty State with Pulsing Breath Animation
// ─────────────────────────────────────────────────────────────────────────────

class _EmptyGroupsState extends StatelessWidget {
  const _EmptyGroupsState({required this.onCreateTap});
  final VoidCallback onCreateTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          children: [
            Icon(
              Icons.groups_outlined,
              size: 54,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 20),
            Text(
              'Split a shared expense',
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 10),
            Text(
              'Create a group for a trip or household to track who paid and who owes what.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: onCreateTap,
              icon: const Icon(Icons.add),
              label: const Text('Create a group'),
            ),
          ],
        ),
      ),
    );
  }
}

class _CreateGroupSheet extends StatefulWidget {
  const _CreateGroupSheet();

  @override
  State<_CreateGroupSheet> createState() => _CreateGroupSheetState();
}

class _CreateGroupSheetState extends State<_CreateGroupSheet> {
  final _nameController = TextEditingController();
  final _descController = TextEditingController();
  final List<SplitMember> _members = [];
  String _selectedEmoji = '👥';
  bool _isSaving = false;

  final FocusNode _nameNode = FocusNode();
  final FocusNode _descNode = FocusNode();

  final List<String> _emojis = [
    '👥',
    '🍕',
    '🏕️',
    '🏠',
    '✈️',
    '🎉',
    '🏋️',
    '💼',
    '🎓',
    '🏖️',
  ];

  @override
  void initState() {
    super.initState();
    _nameNode.addListener(() => setState(() {}));
    _descNode.addListener(() => setState(() {}));

    // Pre-populate members list with current logged-in user as the Admin/creator
    final currentUser = SupabaseService.client.auth.currentUser;
    if (currentUser != null) {
      final emailPrefix = currentUser.email != null
          ? currentUser.email!.split('@').first
          : 'You';
      _members.add(
        SplitMember(id: currentUser.id, name: emailPrefix.toUpperCase()),
      );
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    _nameNode.dispose();
    _descNode.dispose();
    super.dispose();
  }

  void _addMember() {
    HapticFeedback.lightImpact();
    showDialog(
      context: context,
      builder: (ctx) {
        String name = '';
        String upi = '';
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text(
            'Add Member',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                decoration: const InputDecoration(labelText: 'Name'),
                onChanged: (v) => name = v,
                autofocus: true,
              ),
              const SizedBox(height: 12),
              TextField(
                decoration: const InputDecoration(
                  labelText: 'UPI ID (Optional)',
                ),
                onChanged: (v) => upi = v,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                if (name.isNotEmpty) {
                  setState(
                    () => _members.add(
                      SplitMember(name: name, upiId: upi.isEmpty ? null : upi),
                    ),
                  );
                  Navigator.pop(ctx);
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryStart,
              ),
              child: const Text('Add', style: TextStyle(color: Colors.white)),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bottom = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      padding: EdgeInsets.fromLTRB(24, 20, 24, bottom + 24),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        border: Border.all(color: cs.outline.withValues(alpha: 0.1)),
      ),
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: cs.outline.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'New Expense Group',
              style: TextStyle(
                color: cs.onSurface,
                fontSize: 18,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 20),

            // Emoji Picker
            SizedBox(
              height: 52,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                itemCount: _emojis.length,
                itemBuilder: (_, i) {
                  final emoji = _emojis[i];
                  final selected = emoji == _selectedEmoji;
                  return GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _selectedEmoji = emoji);
                    },
                    child: Container(
                      width: 48,
                      height: 48,
                      margin: const EdgeInsets.only(right: 8),
                      decoration: BoxDecoration(
                        color: selected
                            ? AppColors.primaryStart.withValues(alpha: 0.15)
                            : cs.onSurface.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: selected
                              ? AppColors.primaryStart
                              : Colors.transparent,
                          width: 2,
                        ),
                      ),
                      child: Center(
                        child: Text(
                          emoji,
                          style: const TextStyle(fontSize: 22),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 20),

            // Group Name input (focus glow)
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                boxShadow: _nameNode.hasFocus
                    ? [
                        BoxShadow(
                          color: AppColors.primaryStart.withValues(alpha: 0.15),
                          blurRadius: 8,
                          spreadRadius: 1,
                        ),
                      ]
                    : [],
              ),
              child: TextField(
                controller: _nameController,
                focusNode: _nameNode,
                style: TextStyle(
                  color: cs.onSurface,
                  fontWeight: FontWeight.w600,
                ),
                decoration: InputDecoration(
                  labelText: 'Group Name',
                  filled: true,
                  fillColor: cs.onSurface.withValues(alpha: 0.04),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: AppColors.primaryStart,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Description input (focus glow)
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                boxShadow: _descNode.hasFocus
                    ? [
                        BoxShadow(
                          color: AppColors.primaryStart.withValues(alpha: 0.15),
                          blurRadius: 8,
                          spreadRadius: 1,
                        ),
                      ]
                    : [],
              ),
              child: TextField(
                controller: _descController,
                focusNode: _descNode,
                style: TextStyle(
                  color: cs.onSurface,
                  fontWeight: FontWeight.w600,
                ),
                decoration: InputDecoration(
                  labelText: 'Description (Optional)',
                  filled: true,
                  fillColor: cs.onSurface.withValues(alpha: 0.04),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: AppColors.primaryStart,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'MEMBERS',
                  style: TextStyle(
                    color: cs.onSurface.withValues(alpha: 0.5),
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.0,
                  ),
                ),
                IconButton(
                  onPressed: _addMember,
                  icon: const Icon(
                    Icons.add_circle_outline_rounded,
                    color: AppColors.primaryStart,
                  ),
                ),
              ],
            ),

            ..._members.map(
              (m) => Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: cs.onSurface.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: AppColors.primaryEnd.withValues(
                      alpha: 0.18,
                    ),
                    child: Text(
                      m.name[0],
                      style: const TextStyle(
                        color: AppColors.primaryEnd,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  title: Row(
                    children: [
                      Text(
                        m.name,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      if (m.id ==
                          (SupabaseService.client.auth.currentUser?.id ??
                              '')) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            gradient: AppColors.primaryGradient,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            'ADMIN',
                            style: TextStyle(
                              fontFamily: 'Outfit',
                              fontSize: 10,
                              fontWeight: FontWeight.w500,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  subtitle: m.upiId != null
                      ? Text(m.upiId!, style: const TextStyle(fontSize: 11))
                      : null,
                  trailing: IconButton(
                    icon: const Icon(
                      Icons.remove_circle_outline,
                      color: Colors.redAccent,
                      size: 20,
                    ),
                    onPressed: () => setState(() => _members.remove(m)),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _isSaving
                    ? null
                    : () async {
                        if (_nameController.text.trim().isEmpty) return;
                        setState(() => _isSaving = true);
                        HapticFeedback.heavyImpact();

                        try {
                          await context.read<GroupProvider>().createGroup(
                            name: _nameController.text.trim(),
                            description: _descController.text.trim().isEmpty
                                ? null
                                : _descController.text.trim(),
                            emoji: _selectedEmoji,
                            members: _members,
                          );
                          if (mounted) Navigator.pop(context);
                        } finally {
                          if (mounted) setState(() => _isSaving = false);
                        }
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryStart,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: _isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            Colors.white,
                          ),
                        ),
                      )
                    : const Text(
                        'CREATE GROUP',
                        style: TextStyle(
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.5,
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

// ─────────────────────────────────────────────────────────────────────────────
// Edit Group Bottom Sheet with Focus Glow & Member Editing
// ─────────────────────────────────────────────────────────────────────────────

class _EditGroupSheet extends StatefulWidget {
  final Group group;
  const _EditGroupSheet({required this.group});

  @override
  State<_EditGroupSheet> createState() => _EditGroupSheetState();
}

class _EditGroupSheetState extends State<_EditGroupSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _descController;
  late final List<SplitMember> _members;
  late String _selectedEmoji;

  final FocusNode _nameNode = FocusNode();
  final FocusNode _descNode = FocusNode();

  final List<String> _emojis = [
    '👥',
    '🍕',
    '🏕️',
    '🏠',
    '✈️',
    '🎉',
    '🏋️',
    '💼',
    '🎓',
    '🏖️',
  ];

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.group.name);
    _descController = TextEditingController(
      text: widget.group.description ?? '',
    );
    _members = List<SplitMember>.from(widget.group.members);
    _selectedEmoji = widget.group.emoji ?? '👥';
    _nameNode.addListener(() => setState(() {}));
    _descNode.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    _nameNode.dispose();
    _descNode.dispose();
    super.dispose();
  }

  void _addMember() {
    HapticFeedback.lightImpact();
    showDialog(
      context: context,
      builder: (ctx) {
        String name = '';
        String upi = '';
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text(
            'Add Member',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                decoration: const InputDecoration(labelText: 'Name'),
                onChanged: (v) => name = v,
                autofocus: true,
              ),
              const SizedBox(height: 12),
              TextField(
                decoration: const InputDecoration(
                  labelText: 'UPI ID (Optional)',
                ),
                onChanged: (v) => upi = v,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                if (name.isNotEmpty) {
                  setState(
                    () => _members.add(
                      SplitMember(name: name, upiId: upi.isEmpty ? null : upi),
                    ),
                  );
                  Navigator.pop(ctx);
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryStart,
              ),
              child: const Text('Add', style: TextStyle(color: Colors.white)),
            ),
          ],
        );
      },
    );
  }

  void _editMember(SplitMember m) {
    HapticFeedback.lightImpact();
    showDialog(
      context: context,
      builder: (ctx) {
        String name = m.name;
        String upi = m.upiId ?? '';
        final nameCtrl = TextEditingController(text: name);
        final upiCtrl = TextEditingController(text: upi);
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text(
            'Edit Member',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Name'),
                onChanged: (v) => name = v,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: upiCtrl,
                decoration: const InputDecoration(
                  labelText: 'UPI ID (Optional)',
                ),
                onChanged: (v) => upi = v,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                if (name.isNotEmpty) {
                  setState(() {
                    final idx = _members.indexOf(m);
                    if (idx != -1) {
                      _members[idx] = SplitMember(
                        id: m.id,
                        name: name,
                        upiId: upi.isEmpty ? null : upi,
                      );
                    }
                  });
                  Navigator.pop(ctx);
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryStart,
              ),
              child: const Text('Save', style: TextStyle(color: Colors.white)),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bottom = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      padding: EdgeInsets.fromLTRB(24, 20, 24, bottom + 24),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        border: Border.all(color: cs.outline.withValues(alpha: 0.1)),
      ),
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: cs.outline.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Edit Expense Group',
              style: TextStyle(
                color: cs.onSurface,
                fontSize: 18,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 20),

            // Emoji Picker
            SizedBox(
              height: 52,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                itemCount: _emojis.length,
                itemBuilder: (_, i) {
                  final emoji = _emojis[i];
                  final selected = emoji == _selectedEmoji;
                  return GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _selectedEmoji = emoji);
                    },
                    child: Container(
                      width: 48,
                      height: 48,
                      margin: const EdgeInsets.only(right: 8),
                      decoration: BoxDecoration(
                        color: selected
                            ? AppColors.primaryStart.withValues(alpha: 0.15)
                            : cs.onSurface.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: selected
                              ? AppColors.primaryStart
                              : Colors.transparent,
                          width: 2,
                        ),
                      ),
                      child: Center(
                        child: Text(
                          emoji,
                          style: const TextStyle(fontSize: 22),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 20),

            // Group Name input (focus glow)
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                boxShadow: _nameNode.hasFocus
                    ? [
                        BoxShadow(
                          color: AppColors.primaryStart.withValues(alpha: 0.15),
                          blurRadius: 8,
                          spreadRadius: 1,
                        ),
                      ]
                    : [],
              ),
              child: TextField(
                controller: _nameController,
                focusNode: _nameNode,
                style: TextStyle(
                  color: cs.onSurface,
                  fontWeight: FontWeight.w600,
                ),
                decoration: InputDecoration(
                  labelText: 'Group Name',
                  filled: true,
                  fillColor: cs.onSurface.withValues(alpha: 0.04),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: AppColors.primaryStart,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Description input (focus glow)
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                boxShadow: _descNode.hasFocus
                    ? [
                        BoxShadow(
                          color: AppColors.primaryStart.withValues(alpha: 0.15),
                          blurRadius: 8,
                          spreadRadius: 1,
                        ),
                      ]
                    : [],
              ),
              child: TextField(
                controller: _descController,
                focusNode: _descNode,
                style: TextStyle(
                  color: cs.onSurface,
                  fontWeight: FontWeight.w600,
                ),
                decoration: InputDecoration(
                  labelText: 'Description (Optional)',
                  filled: true,
                  fillColor: cs.onSurface.withValues(alpha: 0.04),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: AppColors.primaryStart,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'MEMBERS (TAP TO EDIT)',
                  style: TextStyle(
                    color: cs.onSurface.withValues(alpha: 0.5),
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.0,
                  ),
                ),
                IconButton(
                  onPressed: _addMember,
                  icon: const Icon(
                    Icons.add_circle_outline_rounded,
                    color: AppColors.primaryStart,
                  ),
                ),
              ],
            ),

            ..._members.map(
              (m) => Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: cs.onSurface.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: ListTile(
                  onTap: () => _editMember(m),
                  leading: CircleAvatar(
                    backgroundColor: AppColors.primaryEnd.withValues(
                      alpha: 0.18,
                    ),
                    child: Text(
                      m.name[0],
                      style: const TextStyle(
                        color: AppColors.primaryEnd,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  title: Row(
                    children: [
                      Text(
                        m.name,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      if (m.id == widget.group.createdByUserId) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            gradient: AppColors.primaryGradient,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            'ADMIN',
                            style: TextStyle(
                              fontFamily: 'Outfit',
                              fontSize: 10,
                              fontWeight: FontWeight.w500,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  subtitle: m.upiId != null
                      ? Text(m.upiId!, style: const TextStyle(fontSize: 11))
                      : null,
                  trailing: IconButton(
                    icon: const Icon(
                      Icons.remove_circle_outline,
                      color: Colors.redAccent,
                      size: 20,
                    ),
                    onPressed: () => setState(() => _members.remove(m)),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () async {
                  if (_nameController.text.trim().isEmpty) return;
                  HapticFeedback.heavyImpact();

                  await context.read<GroupProvider>().updateGroup(
                    groupId: widget.group.id,
                    name: _nameController.text.trim(),
                    description: _descController.text.trim().isEmpty
                        ? null
                        : _descController.text.trim(),
                    emoji: _selectedEmoji,
                    members: _members,
                  );

                  if (context.mounted) Navigator.pop(context);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryStart,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: const Text(
                  'SAVE CHANGES',
                  style: TextStyle(
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.5,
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

// ─────────────────────────────────────────────────────────────────────────────
// Group Detail Screen with Sliding Pill Indicator and Large Emoji Header
// ─────────────────────────────────────────────────────────────────────────────

class GroupDetailScreen extends StatefulWidget {
  final Group group;

  const GroupDetailScreen({super.key, required this.group});

  @override
  State<GroupDetailScreen> createState() => _GroupDetailScreenState();
}

class _GroupDetailScreenState extends State<GroupDetailScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<GroupProvider>().loadExpenses(widget.group.id);
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _showEditGroupSheet(BuildContext context, Group currentGroup) {
    HapticFeedback.mediumImpact();
    showModalBottomSheet(
      sheetAnimationStyle: AppMotion.sheet(context),
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _EditGroupSheet(group: currentGroup),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final top = MediaQuery.of(context).padding.top;
    final currentUserId = SupabaseService.client.auth.currentUser?.id ?? '';

    return Consumer<GroupProvider>(
      builder: (context, provider, _) {
        // Resolve updated group dynamically from Provider to prevent stale UI bugs when edited
        final group = provider.groups.firstWhere(
          (g) => g.id == widget.group.id,
          orElse: () => widget.group,
        );

        final isAdmin = group.isAdmin(currentUserId);
        final expenses = provider.expensesForGroup(group.id);
        final linked = context.watch<ExpenseProvider>().expenses.where(
          (e) => e.allocation?.groupId == group.id,
        );
        final total =
            expenses.fold(0.0, (s, e) => s + e.totalAmount) +
            linked.fold<double>(0, (n, e) => n + e.grossAmount);
        final perPerson = group.members.isEmpty
            ? 0.0
            : total / group.members.length;

        return Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          body: Column(
            children: [
              // ── Gradient Hero Header ──────────────────────────────────────────
              Container(
                width: double.infinity,
                padding: EdgeInsets.fromLTRB(20, top + 12, 20, 24),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      AppColors.primaryStart.withValues(
                        alpha: isDark ? 0.85 : 0.92,
                      ),
                      AppColors.primaryEnd.withValues(
                        alpha: isDark ? 0.65 : 0.80,
                      ),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: const BorderRadius.only(
                    bottomLeft: Radius.circular(32),
                    bottomRight: Radius.circular(32),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primaryStart.withValues(alpha: 0.25),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header row (Back button + Settings/Edit button)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        GestureDetector(
                          onTap: () => Navigator.pop(context),
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.arrow_back_ios_new_rounded,
                              color: Colors.white,
                              size: 16,
                            ),
                          ),
                        ),
                        if (isAdmin)
                          GestureDetector(
                            onTap: () => _showEditGroupSheet(context, group),
                            child: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.settings_rounded,
                                color: Colors.white,
                                size: 18,
                              ),
                            ),
                          )
                        else
                          const SizedBox(width: 36),
                      ],
                    ),
                    const SizedBox(height: 20),
                    // Emoji + name row
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.12),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Center(
                            child: Text(
                              group.emoji ?? '\uD83D\uDC65',
                              style: const TextStyle(fontSize: 30),
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                group.name,
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                  letterSpacing: -0.5,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                group.description ??
                                    'Shared expenses split evenly',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.white.withValues(alpha: 0.72),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    // Stats row
                    Row(
                      children: [
                        _statChip(
                          'Total Spent',
                          CurrencyFormatter.format(total),
                        ),
                        const SizedBox(width: 10),
                        _statChip(
                          'Average',
                          CurrencyFormatter.format(perPerson),
                        ),
                        const SizedBox(width: 10),
                        _statChip('Members', '${group.members.length}'),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // ── Pill Tab Bar ──────────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: cs.onSurface.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: TabBar(
                    controller: _tabController,
                    labelColor: Colors.white,
                    unselectedLabelColor: cs.onSurface.withValues(alpha: 0.5),
                    indicatorSize: TabBarIndicatorSize.tab,
                    dividerColor: Colors.transparent,
                    indicator: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      gradient: AppColors.primaryGradient,
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primaryStart.withValues(alpha: 0.3),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    tabs: const [
                      Tab(
                        child: Text(
                          'EXPENSES',
                          style: TextStyle(
                            fontWeight: FontWeight.w500,
                            fontSize: 11,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                      Tab(
                        child: Text(
                          'BALANCES',
                          style: TextStyle(
                            fontWeight: FontWeight.w500,
                            fontSize: 11,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 4),

              // ── Tab Content ───────────────────────────────────────────────────
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _ExpensesTab(group: group),
                    _BalancesTab(group: group),
                  ],
                ),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _showAddExpenseSheet(context),
            backgroundColor: AppColors.primaryStart,
            foregroundColor: Colors.white,
            icon: const Icon(Icons.add_rounded),
            label: const Text(
              'ADD EXPENSE',
              style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 0.5),
            ),
          ),
        );
      },
    );
  }

  Widget _statChip(String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.65),
                fontSize: 10,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showAddExpenseSheet(BuildContext context) {
    HapticFeedback.mediumImpact();
    showModalBottomSheet(
      sheetAnimationStyle: AppMotion.sheet(context),
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddGroupExpenseSheet(group: widget.group),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Expenses Tab
// ─────────────────────────────────────────────────────────────────────────────

class _ExpensesTab extends StatefulWidget {
  final Group group;
  const _ExpensesTab({required this.group});

  @override
  State<_ExpensesTab> createState() => _ExpensesTabState();
}

class _ExpensesTabState extends State<_ExpensesTab> {
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Consumer<GroupProvider>(
      builder: (context, provider, _) {
        final expenses = provider.expensesForGroup(widget.group.id);
        final linked = context
            .watch<ExpenseProvider>()
            .expenses
            .where((e) => e.allocation?.groupId == widget.group.id)
            .toList();

        if (provider.isLoading) {
          return const Center(
            child: CircularProgressIndicator(
              color: AppColors.primaryStart,
              strokeWidth: 2,
            ),
          );
        }

        if (expenses.isEmpty && linked.isEmpty) {
          return Center(
            child: Text(
              'No expenses yet.\nTap ADD EXPENSE to start splitting!',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: cs.onSurface.withValues(alpha: 0.5),
                fontWeight: FontWeight.w500,
                height: 1.4,
              ),
            ),
          );
        }

        return ListView.builder(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          itemCount: expenses.length + linked.length,
          itemBuilder: (_, i) {
            if (i < linked.length) return LinkedPaymentTile(linked[i]);
            final expense = expenses[i - linked.length];
            return Dismissible(
              key: Key(expense.id),
              direction: DismissDirection.endToStart,
              background: Container(
                margin: const EdgeInsets.only(bottom: 12),
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 20),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Icon(
                  Icons.delete_outline_rounded,
                  color: Colors.white,
                  size: 24,
                ),
              ),
              onDismissed: (_) {
                HapticFeedback.mediumImpact();
                provider.deleteExpense(
                  groupId: widget.group.id,
                  expenseId: expense.id,
                );
              },
              child: GestureDetector(
                onTap: () {
                  showModalBottomSheet(
                    sheetAnimationStyle: AppMotion.sheet(context),
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (ctx) => _ExpenseSplitSheet(
                      expense: expense,
                      group: widget.group,
                    ),
                  );
                },
                child: _ExpenseRow(
                  expense: expense,
                  group: widget.group,
                  onDelete: () {
                    HapticFeedback.mediumImpact();
                    provider.deleteExpense(
                      groupId: widget.group.id,
                      expenseId: expense.id,
                    );
                  },
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _ExpenseRow extends StatelessWidget {
  final SplitExpense expense;
  final Group group;
  final VoidCallback onDelete;

  const _ExpenseRow({
    required this.expense,
    required this.group,
    required this.onDelete,
  });

  String _paidByName() {
    try {
      return group.members
          .firstWhere((m) => m.id == expense.paidByMemberId)
          .name;
    } catch (_) {
      return 'Unknown';
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isPending = expense.status == SplitStatus.pending;
    final perPerson = expense.shares.isEmpty
        ? expense.totalAmount
        : expense.totalAmount / expense.shares.length;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: cs.surface.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cs.outline.withValues(alpha: 0.1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Row(
          children: [
            // Left gradient accent bar
            Container(
              width: 4,
              height: 72,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: isPending
                      ? [Colors.orange, Colors.deepOrange]
                      : [AppColors.success, const Color(0xFF10B981)],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
            const SizedBox(width: 14),
            // Status icon
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: (isPending ? Colors.orange : AppColors.success)
                    .withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                isPending
                    ? Icons.receipt_long_outlined
                    : Icons.check_circle_outline_rounded,
                color: isPending ? Colors.orange : AppColors.success,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    expense.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w500,
                      fontSize: 14,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Paid by ${_paidByName()}  •  ${CurrencyFormatter.format(perPerson)}/person',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: cs.onSurface.withValues(alpha: 0.5),
                    ),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ShaderMask(
                  shaderCallback: (b) =>
                      AppColors.primaryGradient.createShader(b),
                  child: Text(
                    CurrencyFormatter.format(expense.totalAmount),
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 15,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: (isPending ? Colors.orange : AppColors.success)
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    isPending ? 'PENDING' : 'SETTLED',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w500,
                      color: isPending ? Colors.orange : AppColors.success,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 4),
            IconButton(
              icon: const Icon(
                Icons.delete_outline_rounded,
                size: 18,
                color: Colors.redAccent,
              ),
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Balances Tab with Settlement Checkmarks & Confetti
// ─────────────────────────────────────────────────────────────────────────────

class _BalancesTab extends StatefulWidget {
  final Group group;
  const _BalancesTab({required this.group});

  @override
  State<_BalancesTab> createState() => _BalancesTabState();
}

class _BalancesTabState extends State<_BalancesTab> {
  Widget _buildAvatar(String name, {List<Color>? colors}) {
    final initials = name.isNotEmpty ? name[0].toUpperCase() : '?';
    final grad = colors ?? [AppColors.primaryStart, AppColors.primaryEnd];
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: grad,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: grad.first.withValues(alpha: 0.3),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Center(
        child: Text(
          initials,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w900,
            fontSize: 14,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Consumer<GroupProvider>(
      builder: (context, provider, _) {
        final debts = provider.debtSummaryForGroup(widget.group.id);

        final linked = context
            .watch<ExpenseProvider>()
            .expenses
            .where(
              (e) =>
                  e.allocation?.groupId == widget.group.id &&
                  e.allocation!.outstanding > 0,
            )
            .toList();
        if (debts.isEmpty && linked.isEmpty) {
          return Center(
            child: TweenAnimationBuilder<double>(
              tween: Tween(
                begin: MediaQuery.disableAnimationsOf(context) ? 1 : 0,
                end: 1,
              ),
              duration: AppMotion.duration(context, AppMotion.chart),
              curve: AppMotion.curve,
              builder: (context, t, child) {
                return Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Transform.scale(
                      scale: .84 + .16 * t,
                      child: Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: AppColors.success.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.success.withValues(alpha: 0.15),
                              blurRadius: 20,
                            ),
                          ],
                        ),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            CustomPaint(
                              size: const Size(120, 120),
                              painter: _ConfettiPainter(progress: t),
                            ),
                            const Icon(
                              Icons.check_circle_rounded,
                              size: 56,
                              color: AppColors.success,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'All settled up! 🎉',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: cs.onSurface,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'No outstanding debts in this group.',
                      style: TextStyle(
                        fontSize: 13,
                        color: cs.onSurface.withValues(alpha: 0.5),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                );
              },
            ),
          );
        }

        return ListView.builder(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          itemCount: debts.length + linked.length,
          itemBuilder: (_, i) {
            if (i < linked.length) return LinkedPaymentTile(linked[i]);
            final debt = debts[i - linked.length];
            final creditor = widget.group.members.firstWhere(
              (m) => m.id == debt.toMemberId,
              orElse: () => SplitMember(name: 'Unknown'),
            );

            final hasUpi = creditor.upiId != null && creditor.upiId!.isNotEmpty;

            return Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: cs.surface.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: cs.outline.withValues(alpha: 0.1)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _buildAvatar(
                        debt.fromName,
                        colors: [Colors.redAccent, Colors.red],
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: cs.onSurface.withValues(alpha: 0.07),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.arrow_forward_rounded,
                          color: cs.onSurface.withValues(alpha: 0.4),
                          size: 14,
                        ),
                      ),
                      const SizedBox(width: 10),
                      _buildAvatar(
                        debt.toName,
                        colors: [AppColors.primaryStart, AppColors.primaryEnd],
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '${debt.fromName} owes ${debt.toName}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: cs.onSurface.withValues(alpha: 0.8),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              CurrencyFormatter.formatPrecise(debt.amount),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w900,
                                color: Colors.redAccent,
                              ),
                            ),
                          ],
                        ),
                      ),
                      GestureDetector(
                        onTap: () async {
                          HapticFeedback.mediumImpact();
                          final launch = await showDialog<bool>(
                            context: context,
                            builder: (context) => AlertDialog(
                              title: Text(
                                'Settle ${CurrencyFormatter.formatPrecise(debt.amount)}?',
                              ),
                              content: Text(
                                'Only confirm if ${debt.fromName} has paid ${debt.toName}. Opening UPI leaves the balance unchanged.',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(context),
                                  child: const Text('Cancel'),
                                ),
                                if (hasUpi)
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.pop(context, true),
                                    child: const Text('Open UPI'),
                                  ),
                                FilledButton(
                                  onPressed: () =>
                                      Navigator.pop(context, false),
                                  child: const Text('Confirm received'),
                                ),
                              ],
                            ),
                          );
                          if (launch == null || !context.mounted) return;
                          final ok = await context
                              .read<GroupProvider>()
                              .settleNetDebt(
                                groupId: widget.group.id,
                                fromMemberId: debt.fromMemberId,
                                toMemberId: debt.toMemberId,
                                netAmount: debt.amount,
                                members: widget.group.members,
                                launchUpi: launch,
                              );

                          if (context.mounted) {
                            if (!ok) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Could not complete the action. Refresh the balance and try again.',
                                  ),
                                ),
                              );
                              return;
                            }
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Row(
                                  children: [
                                    const Icon(
                                      Icons.check_circle_rounded,
                                      color: Colors.green,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        launch
                                            ? 'Check UPI before confirming receipt.'
                                            : 'Payment recorded.',
                                        style: TextStyle(
                                          color: cs.onSurface,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                backgroundColor: cs.surface,
                                behavior: SnackBarBehavior.floating,
                                duration: const Duration(seconds: 2),
                              ),
                            );
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            gradient: hasUpi
                                ? AppColors.primaryGradient
                                : LinearGradient(
                                    colors: [
                                      cs.onSurface.withValues(alpha: 0.12),
                                      cs.onSurface.withValues(alpha: 0.08),
                                    ],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: hasUpi
                                ? [
                                    BoxShadow(
                                      color: AppColors.primaryStart.withValues(
                                        alpha: 0.3,
                                      ),
                                      blurRadius: 8,
                                      offset: const Offset(0, 3),
                                    ),
                                  ]
                                : [],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (hasUpi) ...[
                                const Icon(
                                  Icons.flash_on_rounded,
                                  size: 12,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 4),
                              ],
                              Text(
                                hasUpi ? 'PAY' : 'SETTLE',
                                style: TextStyle(
                                  color: hasUpi
                                      ? Colors.white
                                      : cs.onSurface.withValues(alpha: 0.7),
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (!hasUpi) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          size: 12,
                          color: cs.onSurface.withValues(alpha: 0.35),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Add a UPI ID for ${creditor.name} in Group Settings to pay directly via Google Pay.',
                            style: TextStyle(
                              fontSize: 10,
                              color: cs.onSurface.withValues(alpha: 0.4),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  final double progress;
  _ConfettiPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    if (progress == 0) return;
    final center = Offset(size.width / 2, size.height / 2);
    final paint = Paint()..style = PaintingStyle.fill;

    final double radius = 35 + progress * 25;
    final double maxOpacity = (1.0 - progress).clamp(0.0, 1.0);

    const colors = [
      AppColors.primaryStart,
      AppColors.primaryEnd,
      AppColors.accentAlt,
    ];

    for (int i = 0; i < 6; i++) {
      final angle = (i * 60) * math.pi / 180;
      final x = center.dx + radius * math.cos(angle);
      final y = center.dy + radius * math.sin(angle);

      paint.color = colors[i % colors.length].withValues(alpha: maxOpacity);
      final double particleSize = 2.5 * (1.0 - progress * 0.5);
      canvas.drawCircle(Offset(x, y), particleSize, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

// ─────────────────────────────────────────────────────────────────────────────
// Add Group Expense Bottom Sheet with Focus Glow & spring haptics
// ─────────────────────────────────────────────────────────────────────────────

class _AddGroupExpenseSheet extends StatefulWidget {
  final Group group;

  const _AddGroupExpenseSheet({required this.group});

  @override
  State<_AddGroupExpenseSheet> createState() => _AddGroupExpenseSheetState();
}

class _AddGroupExpenseSheetState extends State<_AddGroupExpenseSheet> {
  final _titleController = TextEditingController();
  final _amountController = TextEditingController();
  late String _selectedPayerId;
  bool _isSaving = false;

  final FocusNode _titleNode = FocusNode();
  final FocusNode _amountNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _selectedPayerId = widget.group.members.isNotEmpty
        ? widget.group.members.first.id
        : '';
    _titleNode.addListener(() => setState(() {}));
    _amountNode.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    _titleNode.dispose();
    _amountNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bottom = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      padding: EdgeInsets.fromLTRB(24, 20, 24, bottom + 24),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        border: Border.all(color: cs.outline.withValues(alpha: 0.1)),
      ),
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: cs.outline.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Add Group Expense',
              style: TextStyle(
                color: cs.onSurface,
                fontSize: 18,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 20),

            // Focus glow on What is this for?
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                boxShadow: _titleNode.hasFocus
                    ? [
                        BoxShadow(
                          color: AppColors.primaryStart.withValues(alpha: 0.15),
                          blurRadius: 8,
                          spreadRadius: 1,
                        ),
                      ]
                    : [],
              ),
              child: TextField(
                controller: _titleController,
                focusNode: _titleNode,
                style: TextStyle(
                  color: cs.onSurface,
                  fontWeight: FontWeight.w600,
                ),
                decoration: InputDecoration(
                  labelText: 'What is this for?',
                  filled: true,
                  fillColor: cs.onSurface.withValues(alpha: 0.04),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: AppColors.primaryStart,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Focus glow on Total Amount
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                boxShadow: _amountNode.hasFocus
                    ? [
                        BoxShadow(
                          color: AppColors.primaryStart.withValues(alpha: 0.15),
                          blurRadius: 8,
                          spreadRadius: 1,
                        ),
                      ]
                    : [],
              ),
              child: TextField(
                controller: _amountController,
                focusNode: _amountNode,
                keyboardType: TextInputType.number,
                style: TextStyle(
                  color: cs.onSurface,
                  fontWeight: FontWeight.w600,
                ),
                decoration: InputDecoration(
                  labelText: 'Total Amount',
                  prefixText: '₹ ',
                  filled: true,
                  fillColor: cs.onSurface.withValues(alpha: 0.04),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: AppColors.primaryStart,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),

            Text(
              'PAID BY',
              style: TextStyle(
                color: cs.onSurface.withValues(alpha: 0.5),
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.0,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: widget.group.members.map((member) {
                final selected = member.id == _selectedPayerId;
                return ChoiceChip(
                  label: Text(member.name),
                  selected: selected,
                  onSelected: (_) {
                    HapticFeedback.selectionClick();
                    setState(() => _selectedPayerId = member.id);
                  },
                  selectedColor: AppColors.primaryStart.withValues(alpha: 0.15),
                  labelStyle: TextStyle(
                    color: selected
                        ? AppColors.primaryStart
                        : cs.onSurface.withValues(alpha: 0.6),
                    fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 28),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _isSaving
                    ? null
                    : () async {
                        final amount =
                            double.tryParse(_amountController.text) ?? 0;
                        if (_titleController.text.trim().isEmpty ||
                            amount <= 0) {
                          return;
                        }
                        setState(() => _isSaving = true);
                        HapticFeedback.heavyImpact();

                        try {
                          await context.read<GroupProvider>().addExpense(
                            groupId: widget.group.id,
                            title: _titleController.text.trim(),
                            totalAmount: amount,
                            paidByMemberId: _selectedPayerId,
                            members: widget.group.members,
                          );
                          if (mounted) Navigator.pop(context);
                        } finally {
                          if (mounted) setState(() => _isSaving = false);
                        }
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryStart,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: _isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            Colors.white,
                          ),
                        ),
                      )
                    : const Text(
                        'ADD EXPENSE',
                        style: TextStyle(
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.5,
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

// ─────────────────────────────────────────────────────────────────────────────
// Premium Glassmorphic Expense Splits & Settlement Sheet
// ─────────────────────────────────────────────────────────────────────────────

class _ExpenseSplitSheet extends StatefulWidget {
  final SplitExpense expense;
  final Group group;

  const _ExpenseSplitSheet({required this.expense, required this.group});

  @override
  State<_ExpenseSplitSheet> createState() => _ExpenseSplitSheetState();
}

class _ExpenseSplitSheetState extends State<_ExpenseSplitSheet>
    with WidgetsBindingObserver {
  bool _isObservingUpi = false;
  String? _observedMemberId;
  double? _observedAmount;
  String? _observedName;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _isObservingUpi) {
      _isObservingUpi = false;
      _showConfirmationSheet();
    }
  }

  void _showConfirmationSheet() {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      sheetAnimationStyle: AppMotion.sheet(context),
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: cs.surface.withValues(alpha: 0.85),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(28),
              topRight: Radius.circular(28),
            ),
            border: Border(
              top: BorderSide(
                color: cs.outline.withValues(alpha: isDark ? 0.25 : 0.12),
              ),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: cs.onSurface.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Confirm Settlement',
                style: TextStyle(
                  fontFamily: 'Outfit',
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: cs.onSurface,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Did you complete the payment of ${CurrencyFormatter.format(_observedAmount ?? 0.0)} to ${_observedName ?? 'this member'}?',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Outfit',
                  fontSize: 14,
                  color: cs.onSurface.withValues(alpha: 0.7),
                ),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        side: BorderSide(
                          color: cs.outline.withValues(alpha: 0.3),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Text(
                        'NO, CANCEL',
                        style: TextStyle(
                          fontFamily: 'Outfit',
                          fontWeight: FontWeight.bold,
                          color: cs.onSurface.withValues(alpha: 0.8),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () async {
                        Navigator.pop(ctx); // Close confirmation bottom sheet
                        await _markPaidAction(_observedMemberId!);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryStart,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Text(
                        '✓ YES, MARK PAID',
                        style: TextStyle(
                          fontFamily: 'Outfit',
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _markPaidAction(String memberId) async {
    try {
      await GroupService.markSettlementPaid(widget.expense.id, memberId);
      if (mounted) {
        // Refresh provider
        await context.read<GroupProvider>().loadExpenses(widget.group.id);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Settlement marked as paid successfully!'),
          ),
        );
        Navigator.pop(context); // Close split detail sheet
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: ${e.toString()}')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentUserId = SupabaseService.client.auth.currentUser?.id ?? '';
    final isAdmin = widget.group.isAdmin(currentUserId);

    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
      child: Container(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          MediaQuery.of(context).viewInsets.bottom + 24,
        ),
        decoration: BoxDecoration(
          color: cs.surface.withValues(alpha: 0.8),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(28),
            topRight: Radius.circular(28),
          ),
          border: Border(
            top: BorderSide(
              color: cs.outline.withValues(alpha: isDark ? 0.25 : 0.12),
            ),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: cs.onSurface.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.expense.title,
                        style: TextStyle(
                          fontFamily: 'Outfit',
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: cs.onSurface,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Total: ${CurrencyFormatter.format(widget.expense.totalAmount)}',
                        style: TextStyle(
                          fontFamily: 'Outfit',
                          fontSize: 14,
                          color: cs.onSurface.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: widget.expense.status == SplitStatus.settled
                        ? AppColors.success.withValues(alpha: 0.18)
                        : widget.expense.status == SplitStatus.partiallyPaid
                        ? AppColors.primaryEnd.withValues(alpha: 0.18)
                        : AppColors.accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    widget.expense.status.name.toUpperCase(),
                    style: TextStyle(
                      fontFamily: 'Outfit',
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: widget.expense.status == SplitStatus.settled
                          ? AppColors.success
                          : widget.expense.status == SplitStatus.partiallyPaid
                          ? AppColors.primaryEnd
                          : AppColors.accent,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Text(
              'INDIVIDUAL SPLITS',
              style: TextStyle(
                fontFamily: 'Outfit',
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.0,
                color: cs.onSurface.withValues(alpha: 0.4),
              ),
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 300),
              child: SingleChildScrollView(
                child: Column(
                  children: widget.expense.shares.entries.map((entry) {
                    final memberId = entry.key;
                    final shareAmount = entry.value;
                    final isSettled =
                        widget.expense.settlementStatus[memberId] ?? false;

                    final member = widget.group.members.firstWhere(
                      (m) => m.id == memberId,
                      orElse: () =>
                          SplitMember(id: memberId, name: 'Unknown Member'),
                    );

                    final isPayer = widget.expense.paidByMemberId == memberId;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: cs.onSurface.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isPayer
                              ? AppColors.primaryStart.withValues(alpha: 0.2)
                              : cs.outline.withValues(alpha: 0.05),
                        ),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: isPayer
                                ? AppColors.primaryStart.withValues(alpha: 0.18)
                                : AppColors.primaryEnd.withValues(alpha: 0.12),
                            child: Text(
                              member.name[0].toUpperCase(),
                              style: TextStyle(
                                color: isPayer
                                    ? AppColors.primaryStart
                                    : AppColors.primaryEnd,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      member.name,
                                      style: TextStyle(
                                        fontFamily: 'Outfit',
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: cs.onSurface,
                                      ),
                                    ),
                                    if (isPayer) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.primaryStart
                                              .withValues(alpha: 0.15),
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                        ),
                                        child: Text(
                                          'PAID',
                                          style: TextStyle(
                                            fontFamily: 'Outfit',
                                            fontSize: 9,
                                            fontWeight: FontWeight.bold,
                                            color: AppColors.primaryStart,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  isPayer
                                      ? 'Contributed ${CurrencyFormatter.format(shareAmount)}'
                                      : 'Owes ${CurrencyFormatter.format(shareAmount)}',
                                  style: TextStyle(
                                    fontFamily: 'Outfit',
                                    fontSize: 12,
                                    color: cs.onSurface.withValues(alpha: 0.5),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (isSettled || isPayer)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.success.withValues(
                                  alpha: 0.12,
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.check_circle_rounded,
                                    color: AppColors.success,
                                    size: 12,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'SETTLED',
                                    style: TextStyle(
                                      fontFamily: 'Outfit',
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.success,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else ...[
                            // Unsettled actions
                            if (isAdmin) ...[
                              // Admin actions: GPay + Mark as Paid
                              IconButton(
                                icon: const Icon(
                                  Icons.payment_rounded,
                                  color: AppColors.primaryEnd,
                                  size: 20,
                                ),
                                tooltip: 'Pay via GPay',
                                onPressed: () async {
                                  _observedMemberId = memberId;
                                  _observedAmount = shareAmount;
                                  _observedName = member.name;
                                  _isObservingUpi = true;

                                  // Launch UPI only (No immediate database update)
                                  await context
                                      .read<GroupProvider>()
                                      .launchUPIOnly(
                                        groupId: widget.group.id,
                                        expense: widget.expense,
                                        member: member,
                                      );
                                },
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.check_circle_outline_rounded,
                                  color: AppColors.success,
                                  size: 20,
                                ),
                                tooltip: 'Mark as Paid',
                                onPressed: () => _markPaidAction(memberId),
                              ),
                            ] else ...[
                              // Non-admin actions: GPay only (no Mark as Paid)
                              IconButton(
                                icon: const Icon(
                                  Icons.payment_rounded,
                                  color: AppColors.primaryEnd,
                                  size: 20,
                                ),
                                tooltip: 'Pay via GPay',
                                onPressed: () async {
                                  // Launch UPI only (No immediate database update)
                                  await context
                                      .read<GroupProvider>()
                                      .launchUPIOnly(
                                        groupId: widget.group.id,
                                        expense: widget.expense,
                                        member: member,
                                      );
                                },
                              ),
                            ],
                          ],
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
