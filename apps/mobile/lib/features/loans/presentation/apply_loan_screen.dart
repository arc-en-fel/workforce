import 'package:flutter/material.dart';
import '../../../services/loans_service.dart';
import '../../workspace/domain/models.dart';

class ApplyLoanScreen extends StatefulWidget {
  const ApplyLoanScreen({
    super.key,
    required this.membership,
    required this.loansService,
  });

  final Membership membership;
  final LoansService loansService;

  @override
  State<ApplyLoanScreen> createState() => _ApplyLoanScreenState();
}

class _ApplyLoanScreenState extends State<ApplyLoanScreen> {
  late TextEditingController _principalController;
  late TextEditingController _termController;
  late TextEditingController _reasonController;
  bool _isLoading = false;
  String? _errorMessage;
  String? _successMessage;

  @override
  void initState() {
    super.initState();
    _principalController = TextEditingController();
    _termController = TextEditingController(text: '12');
    _reasonController = TextEditingController();
  }

  @override
  void dispose() {
    _principalController.dispose();
    _termController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  Future<void> _submitApplication() async {
    if (_principalController.text.isEmpty ||
        _termController.text.isEmpty ||
        _reasonController.text.isEmpty) {
      setState(() {
        _errorMessage = 'Please fill all fields';
      });
      return;
    }

    final principal = num.tryParse(_principalController.text);
    final term = int.tryParse(_termController.text);

    if (principal == null || principal <= 0) {
      setState(() {
        _errorMessage = 'Please enter a valid principal amount';
      });
      return;
    }

    if (term == null || term <= 0) {
      setState(() {
        _errorMessage = 'Please enter a valid term (months)';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _successMessage = null;
    });

    try {
      final result = await widget.loansService.createLoanApplication(
        employeeId: widget.membership.employeeId ?? widget.membership.id,
        principalAmount: principal,
        requestedMonths: term,
        reason: _reasonController.text,
      );

      if (mounted) {
        if (result.status == 'SUCCESS' || result.status == 'PENDING_MANAGER_REVIEW' || result.status == 'PENDING_ADMIN_APPROVAL') {
          setState(() {
            _successMessage = 'Loan application submitted successfully';
            _principalController.clear();
            _termController.text = '12';
            _reasonController.clear();
          });
          showDialog(
            context: context,
            builder: (BuildContext context) => AlertDialog(
              title: const Text('Success'),
              content: Text('Loan application submitted.\nID: ${result.loanId}'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('OK'),
                ),
              ],
            ),
          );
        } else {
          setState(() {
            _errorMessage = result.error ?? 'Failed to submit application';
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Error: ${e.toString()}';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Apply for Loan'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_errorMessage != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 16.0),
                child: Container(
                  padding: const EdgeInsets.all(12.0),
                  decoration: BoxDecoration(
                    color: Colors.red.shade100,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.red),
                  ),
                  child: Text(
                    _errorMessage!,
                    style: TextStyle(color: Colors.red.shade900),
                  ),
                ),
              ),
            if (_successMessage != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 16.0),
                child: Container(
                  padding: const EdgeInsets.all(12.0),
                  decoration: BoxDecoration(
                    color: Colors.green.shade100,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.green),
                  ),
                  child: Text(
                    _successMessage!,
                    style: TextStyle(color: Colors.green.shade900),
                  ),
                ),
              ),
            const Text(
              'Loan Principal Amount',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _principalController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                hintText: 'Enter amount (e.g., 100000)',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Loan Term (Months)',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _termController,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                hintText: 'Enter number of months (e.g., 12)',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Reason',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _reasonController,
              maxLines: 4,
              decoration: InputDecoration(
                hintText: 'Explain the reason for loan',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _submitApplication,
                child: _isLoading
                    ? const SizedBox(
                        height: 24,
                        width: 24,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Submit Application'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
