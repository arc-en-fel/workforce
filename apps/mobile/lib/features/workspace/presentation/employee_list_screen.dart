import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/widgets/workspace_widgets.dart';
import '../domain/models.dart';
import '../domain/workforce_repository.dart';

class EmployeeListScreen extends StatefulWidget {
  const EmployeeListScreen({
    super.key,
    required this.repository,
    required this.membership,
  });
  final WorkforceRepository repository;
  final Membership membership;
  @override
  State<EmployeeListScreen> createState() => _EmployeeListScreenState();
}

class _EmployeeListScreenState extends State<EmployeeListScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  Future<EmployeePage>? _future;
  String _status = 'all';
  int _offset = 0;
  static const _pageSize = 25;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant EmployeeListScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.membership.id != widget.membership.id ||
        oldWidget.membership.role != widget.membership.role) {
      _offset = 0;
      _search.clear();
      _load();
    }
  }

  void _load() {
    if (widget.membership.canViewDirectory) {
      _future = widget.repository.employees(
        widget.membership.companyId,
        search: _search.text.trim(),
        status: _status,
        offset: _offset,
        limit: _pageSize,
      );
    }
  }

  void _refresh() => setState(_load);
  void _searchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) {
        setState(() {
          _offset = 0;
          _load();
        });
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.membership.canViewDirectory) return const AccessDeniedPanel();
    return WorkspacePage(
      children: [
        PageHeader(
          title: widget.membership.isAdmin ? 'Employees' : 'Your team',
          subtitle: widget.membership.isAdmin
              ? 'Manage employee details, branches and reporting lines.'
              : 'Work profiles for employees assigned to you.',
          actions: [
            IconButton.filledTonal(
              onPressed: _refresh,
              tooltip: 'Refresh employees',
              icon: const Icon(Icons.refresh),
            ),
            if (widget.membership.isAdmin)
              FilledButton.icon(
                onPressed: () => context.go('/employees/new'),
                icon: const Icon(Icons.add),
                label: const Text('Add employee'),
              ),
          ],
        ),
        ContentCard(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final search = TextField(
                controller: _search,
                onChanged: _searchChanged,
                maxLength: 100,
                decoration: const InputDecoration(
                  labelText: 'Search employees',
                  hintText: 'Name or employee code',
                  prefixIcon: Icon(Icons.search),
                  counterText: '',
                ),
                textInputAction: TextInputAction.search,
                onSubmitted: (_) {
                  _debounce?.cancel();
                  setState(() {
                    _offset = 0;
                    _load();
                  });
                },
              );
              final status = DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _status,
                decoration: const InputDecoration(labelText: 'Status'),
                items: const [
                  DropdownMenuItem(value: 'all', child: Text('All employees')),
                  DropdownMenuItem(value: 'active', child: Text('Active')),
                  DropdownMenuItem(value: 'inactive', child: Text('Inactive')),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() {
                      _status = value;
                      _offset = 0;
                      _load();
                    });
                  }
                },
              );
              return constraints.maxWidth < 600
                  ? Column(
                      children: [search, const SizedBox(height: 16), status],
                    )
                  : Row(
                      children: [
                        Expanded(child: search),
                        const SizedBox(width: 16),
                        SizedBox(width: 220, child: status),
                      ],
                    );
            },
          ),
        ),
        const SizedBox(height: 20),
        AsyncContent(
          future: _future!,
          onRetry: _refresh,
          builder: (page) {
            if (page.items.isEmpty) {
              return MessagePanel(
                icon: Icons.person_search_outlined,
                title: _search.text.isNotEmpty || _status != 'all'
                    ? 'No matching employees'
                    : 'No employees yet',
                message: _search.text.isNotEmpty || _status != 'all'
                    ? 'Try a different name, employee code or status.'
                    : widget.membership.isAdmin
                    ? 'Create the first employee record to get started.'
                    : 'Your administrator can assign employees to your team.',
                action: _offset > 0
                    ? OutlinedButton(
                        onPressed: () => setState(() {
                          _offset = 0;
                          _load();
                        }),
                        child: const Text('Return to first page'),
                      )
                    : null,
              );
            }
            return Column(
              children: [
                ContentCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (var i = 0; i < page.items.length; i++) ...[
                        if (i > 0) const Divider(height: 1),
                        EmployeeTile(
                          employee: page.items[i],
                          onTap: () =>
                              context.go('/employees/${page.items[i].id}'),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 20,
                  runSpacing: 12,
                  children: [
                    Text(
                      '${_offset + 1}–${_offset + page.items.length} of ${page.total} employees',
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton.outlined(
                          onPressed: _offset == 0
                              ? null
                              : () => setState(() {
                                  _offset -= _pageSize;
                                  _load();
                                }),
                          tooltip: 'Previous page',
                          icon: const Icon(Icons.chevron_left),
                        ),
                        const SizedBox(width: 8),
                        IconButton.outlined(
                          onPressed: _offset + page.items.length >= page.total
                              ? null
                              : () => setState(() {
                                  _offset += _pageSize;
                                  _load();
                                }),
                          tooltip: 'Next page',
                          icon: const Icon(Icons.chevron_right),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}
