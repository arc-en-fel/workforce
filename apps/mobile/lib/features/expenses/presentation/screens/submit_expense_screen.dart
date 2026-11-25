import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../data/models/expense_model.dart';
import '../../data/services/expense_service.dart';

class SubmitExpenseScreen extends StatefulWidget {
  final String companyId;
  final String employeeId;

  const SubmitExpenseScreen({
    Key? key,
    required this.companyId,
    required this.employeeId,
  }) : super(key: key);

  @override
  State<SubmitExpenseScreen> createState() => _SubmitExpenseScreenState();
}

class _SubmitExpenseScreenState extends State<SubmitExpenseScreen> {
  late ExpenseService _expenseService;
  ExpenseClaim? _currentClaim;
  List<ExpenseCategory> _categories = [];
  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      _expenseService = ExpenseService(Provider.of(context, listen: false));
      
      // Create a new expense claim
      final claim = await _expenseService.createExpenseClaim(
        companyId: widget.companyId,
        employeeId: widget.employeeId,
      );
      
      // Load categories
      final categories = await _expenseService.getExpenseCategories(
        companyId: widget.companyId,
      );

      setState(() {
        _currentClaim = claim;
        _categories = categories;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _error = 'Failed to load: $e';
        _isLoading = false;
      });
    }
  }

  Future<void> _addExpenseItem() async {
    // Show dialog to add expense item
    showDialog(
      context: context,
      builder: (context) => _AddExpenseItemDialog(
        categories: _categories,
        onAdd: (description, categoryId, amount, expenseDate) async {
          try {
            final item = await _expenseService.addExpenseItem(
              claimId: _currentClaim!.id,
              categoryId: categoryId,
              description: description,
              expenseDate: expenseDate,
              amount: amount,
            );

            final updatedClaim = await _expenseService.getExpenseClaim(
              companyId: widget.companyId,
              claimId: _currentClaim!.id,
            );

            setState(() {
              _currentClaim = updatedClaim;
            });

            if (!mounted) return;
            Navigator.pop(context);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Expense item added')),
            );
          } catch (e) {
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Error: $e')),
            );
          }
        },
      ),
    );
  }

  Future<void> _submitClaim() async {
    if (_currentClaim == null || (_currentClaim?.items?.isEmpty ?? true)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please add at least one expense item')),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      await _expenseService.submitExpenseClaim(
        companyId: widget.companyId,
        claimId: _currentClaim!.id,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Expense claim submitted for review')),
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    } finally {
      setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Submit Expense')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Submit Expense')),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(_error!),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Go Back'),
              ),
            ],
          ),
        ),
      );
    }

    final items = _currentClaim?.items ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Submit Expense Claim'),
        actions: [
          if (_currentClaim?.isDraft ?? false)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: Chip(label: Text('${items.length} items')),
              ),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Header
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Expense Claim',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Total Amount:'),
                      Text(
                        'Rs. ${_currentClaim?.totalAmount.toStringAsFixed(2) ?? '0.00'}',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(color: Colors.green),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Expenses list
          if (items.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Text(
                  'No expenses added yet',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            )
          else
            Column(
              children: items
                  .map(
                    (item) => Dismissible(
                      key: ValueKey(item.id),
                      direction: DismissDirection.endToStart,
                      onDismissed: (direction) async {
                        try {
                          await _expenseService.removeExpenseItem(
                            itemId: item.id,
                          );

                          final updatedClaim =
                              await _expenseService.getExpenseClaim(
                            companyId: widget.companyId,
                            claimId: _currentClaim!.id,
                          );

                          setState(() {
                            _currentClaim = updatedClaim;
                          });
                        } catch (e) {
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Error: $e')),
                          );
                        }
                      },
                      background: Container(
                        color: Colors.red,
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 16),
                        child: const Icon(Icons.delete, color: Colors.white),
                      ),
                      child: Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          title: Text(item.description),
                          subtitle: Text(
                            'Rs. ${item.amount.toStringAsFixed(2)}',
                          ),
                          trailing: Text(
                            item.expenseDate.toString().split(' ')[0],
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),

          const SizedBox(height: 24),

          // Add button
          if (_currentClaim?.isDraft ?? false)
            ElevatedButton.icon(
              onPressed: _addExpenseItem,
              icon: const Icon(Icons.add),
              label: const Text('Add Expense'),
            ),
          const SizedBox(height: 16),

          // Submit button
          if (_currentClaim?.isDraft ?? false)
            ElevatedButton(
              onPressed: _isSubmitting ? null : _submitClaim,
              child: _isSubmitting
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Submit Claim'),
            ),
        ],
      ),
    );
  }
}

class _AddExpenseItemDialog extends StatefulWidget {
  final List<ExpenseCategory> categories;
  final Function(String description, String categoryId, double amount,
      DateTime expenseDate) onAdd;

  const _AddExpenseItemDialog({
    required this.categories,
    required this.onAdd,
  });

  @override
  State<_AddExpenseItemDialog> createState() => _AddExpenseItemDialogState();
}

class _AddExpenseItemDialogState extends State<_AddExpenseItemDialog> {
  late TextEditingController _descriptionController;
  late TextEditingController _amountController;
  String? _selectedCategoryId;
  DateTime _selectedDate = DateTime.now();

  @override
  void initState() {
    super.initState();
    _descriptionController = TextEditingController();
    _amountController = TextEditingController();
    if (widget.categories.isNotEmpty) {
      _selectedCategoryId = widget.categories[0].id;
    }
  }

  @override
  void dispose() {
    _descriptionController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add Expense Item'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              value: _selectedCategoryId,
              items: widget.categories
                  .map((cat) => DropdownMenuItem(value: cat.id, child: Text(cat.name)))
                  .toList(),
              onChanged: (value) => setState(() => _selectedCategoryId = value),
              decoration: const InputDecoration(labelText: 'Category'),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _descriptionController,
              decoration: const InputDecoration(
                labelText: 'Description',
                hintText: 'e.g., Taxi to office',
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Amount (Rs.)',
                hintText: '0.00',
              ),
            ),
            const SizedBox(height: 16),
            ListTile(
              title: const Text('Date'),
              subtitle: Text(_selectedDate.toString().split(' ')[0]),
              onTap: () async {
                final pickedDate = await showDatePicker(
                  context: context,
                  initialDate: _selectedDate,
                  firstDate: DateTime.now().subtract(const Duration(days: 90)),
                  lastDate: DateTime.now(),
                );
                if (pickedDate != null) {
                  setState(() => _selectedDate = pickedDate);
                }
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () {
            if (_selectedCategoryId == null ||
                _descriptionController.text.isEmpty ||
                _amountController.text.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Please fill all fields')),
              );
              return;
            }

            widget.onAdd(
              _descriptionController.text,
              _selectedCategoryId!,
              double.parse(_amountController.text),
              _selectedDate,
            );
          },
          child: const Text('Add'),
        ),
      ],
    );
  }
}
