import 'package:flutter/material.dart';
import '../../../core/errors/app_error.dart';
import '../../../core/validation/validators.dart';
import '../../../core/widgets/workspace_widgets.dart';
import '../domain/models.dart';
import '../domain/workforce_repository.dart';

class BranchesScreen extends StatefulWidget {
  const BranchesScreen({
    super.key,
    required this.repository,
    required this.membership,
  });
  final WorkforceRepository repository;
  final Membership membership;
  @override
  State<BranchesScreen> createState() => _BranchesScreenState();
}

class _BranchesScreenState extends State<BranchesScreen> {
  Future<List<Branch>>? _future;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant BranchesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.membership.id != widget.membership.id ||
        oldWidget.membership.role != widget.membership.role) {
      _load();
    }
  }

  void _load() {
    if (widget.membership.isAdmin) {
      _future = widget.repository.branches(widget.membership.companyId);
    }
  }

  void _refresh() => setState(_load);
  Future<void> _edit([Branch? branch]) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _BranchDialog(
        repository: widget.repository,
        membership: widget.membership,
        branch: branch,
      ),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(branch == null ? 'Branch created.' : 'Branch updated.'),
        ),
      );
      _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.membership.isAdmin) return const AccessDeniedPanel();
    return WorkspacePage(
      children: [
        PageHeader(
          title: 'Branches',
          subtitle: 'Organize employees by their place of work.',
          actions: [
            IconButton.filledTonal(
              onPressed: _refresh,
              tooltip: 'Refresh branches',
              icon: const Icon(Icons.refresh),
            ),
            FilledButton.icon(
              onPressed: _edit,
              icon: const Icon(Icons.add),
              label: const Text('Add branch'),
            ),
          ],
        ),
        AsyncContent(
          future: _future!,
          onRetry: _refresh,
          builder: (branches) {
            if (branches.isEmpty) {
              return MessagePanel(
                icon: Icons.apartment_outlined,
                title: 'Add your first branch',
                message:
                    'Create a branch with a local timezone, then assign employees to it.',
                action: FilledButton.icon(
                  onPressed: _edit,
                  icon: const Icon(Icons.add),
                  label: const Text('Add branch'),
                ),
              );
            }
            return LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth < 650
                    ? 1
                    : constraints.maxWidth < 1050
                    ? 2
                    : 3;
                final width =
                    (constraints.maxWidth - 20 * (columns - 1)) / columns;
                return Wrap(
                  spacing: 20,
                  runSpacing: 20,
                  children: branches
                      .map(
                        (branch) => SizedBox(
                          width: width,
                          child: ContentCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.apartment_outlined,
                                      color: Color(0xFF2864EC),
                                    ),
                                    const Spacer(),
                                    StatusPill(active: branch.isActive),
                                  ],
                                ),
                                const SizedBox(height: 24),
                                Text(
                                  branch.name,
                                  style: Theme.of(context).textTheme.titleLarge
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  branch.code,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: const Color(0xFF65748B),
                                      ),
                                ),
                                const SizedBox(height: 20),
                                Text(
                                  branch.timezone,
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  branch.address ?? 'Address not provided',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                const SizedBox(height: 20),
                                OutlinedButton.icon(
                                  onPressed: () => _edit(branch),
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 18,
                                  ),
                                  label: const Text('Edit branch'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                      .toList(),
                );
              },
            );
          },
        ),
      ],
    );
  }
}

class _BranchDialog extends StatefulWidget {
  const _BranchDialog({
    required this.repository,
    required this.membership,
    this.branch,
  });
  final WorkforceRepository repository;
  final Membership membership;
  final Branch? branch;
  @override
  State<_BranchDialog> createState() => _BranchDialogState();
}

class _BranchDialogState extends State<_BranchDialog> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController(),
      _name = TextEditingController(),
      _timezone = TextEditingController(),
      _address = TextEditingController();
  final _commandKey = OperationKey();
  bool _active = true, _saving = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    final branch = widget.branch;
    _code.text = branch?.code ?? '';
    _name.text = branch?.name ?? '';
    _timezone.text = branch?.timezone ?? widget.membership.companyTimezone;
    _address.text = branch?.address ?? '';
    _active = branch?.isActive ?? true;
  }

  @override
  void dispose() {
    for (final controller in [_code, _name, _timezone, _address]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    final payload = <String, dynamic>{
      if (widget.branch != null) 'id': widget.branch!.id,
      if (widget.branch != null) 'row_version': widget.branch!.rowVersion,
      'code': _code.text.trim().toUpperCase(),
      'name': _name.text.trim(),
      'timezone': _timezone.text.trim(),
      'address': _address.text.trim().isEmpty ? null : _address.text.trim(),
      'is_active': _active,
    };
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repository.saveBranch(
        widget.membership.companyId,
        payload,
        _commandKey.forPayload(payload),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      title: Text(widget.branch == null ? 'Add branch' : 'Edit branch'),
      scrollable: true,
      content: SizedBox(
        width: 460,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) InlineError(_error!),
              TextFormField(
                controller: _name,
                enabled: !_saving,
                decoration: const InputDecoration(labelText: 'Branch name *'),
                validator: (value) =>
                    Validators.requiredText(value, label: 'Name', min: 2),
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _code,
                enabled: !_saving,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(labelText: 'Branch code *'),
                validator: Validators.code,
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _timezone,
                enabled: !_saving,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'Timezone *',
                  helperText: 'IANA name, e.g. Asia/Kolkata or Europe/London',
                ),
                validator: (value) =>
                    Validators.requiredText(value, label: 'Timezone', max: 100),
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _address,
                enabled: !_saving,
                maxLines: 3,
                maxLength: 500,
                decoration: const InputDecoration(labelText: 'Address'),
              ),
              if (widget.branch != null)
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Active branch'),
                  subtitle: const Text(
                    'Move active employees before deactivating a branch.',
                  ),
                  value: _active,
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _active = value),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving…' : 'Save branch'),
        ),
      ],
    ),
  );
}
