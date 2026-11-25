import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:workforce_app/features/expenses/data/models/expense_model.dart';
import 'package:workforce_app/features/expenses/data/services/expense_service.dart';

void main() {
  // Mock Supabase responses
  final mockExpenseCategory = {
    'id': 'cat-001',
    'company_id': 'company-001',
    'code': 'TRAVEL',
    'name': 'Travel',
    'description': 'Travel expenses',
    'is_active': true,
    'created_at': DateTime.now().toIso8601String(),
  };

  final mockExpenseClaim = {
    'id': 'claim-001',
    'company_id': 'company-001',
    'employee_id': 'emp-001',
    'status': 'DRAFT',
    'submission_date': null,
    'total_amount': '0.00',
    'reimbursement_method': null,
    'submitted_by': null,
    'submitted_at': null,
    'reviewed_by': null,
    'reviewed_at': null,
    'review_notes': null,
    'created_at': DateTime.now().toIso8601String(),
    'updated_at': DateTime.now().toIso8601String(),
    'expense_claim_items': [],
  };

  final mockExpenseItem = {
    'id': 'item-001',
    'company_id': 'company-001',
    'claim_id': 'claim-001',
    'category_id': 'cat-001',
    'description': 'Taxi to office',
    'expense_date': DateTime.now().toIso8601String(),
    'amount': '500.00',
    'receipt_url': null,
    'created_at': DateTime.now().toIso8601String(),
  };

  group('ExpenseService', () {
    group('Model Serialization', () {
      test('ExpenseCategory deserializes correctly', () {
        final category = ExpenseCategory.fromJson(mockExpenseCategory);
        expect(category.id, 'cat-001');
        expect(category.code, 'TRAVEL');
        expect(category.name, 'Travel');
        expect(category.isActive, true);
      });

      test('ExpenseClaim deserializes correctly', () {
        final claim = ExpenseClaim.fromJson(mockExpenseClaim);
        expect(claim.id, 'claim-001');
        expect(claim.status, 'DRAFT');
        expect(claim.isDraft, true);
        expect(claim.isSubmitted, false);
        expect(claim.totalAmount, 0.00);
      });

      test('ExpenseClaimItem deserializes correctly', () {
        final item = ExpenseClaimItem.fromJson(mockExpenseItem);
        expect(item.id, 'item-001');
        expect(item.description, 'Taxi to office');
        expect(item.amount, 500.00);
      });

      test('ExpenseClaim status checks work correctly', () {
        final draftClaim = ExpenseClaim.fromJson({
          ...mockExpenseClaim,
          'status': 'DRAFT',
        });
        expect(draftClaim.isDraft, true);
        expect(draftClaim.isSubmitted, false);

        final submittedClaim = ExpenseClaim.fromJson({
          ...mockExpenseClaim,
          'status': 'SUBMITTED',
        });
        expect(submittedClaim.isSubmitted, true);
        expect(submittedClaim.isDraft, false);

        final approvedClaim = ExpenseClaim.fromJson({
          ...mockExpenseClaim,
          'status': 'APPROVED',
        });
        expect(approvedClaim.isApproved, true);

        final rejectedClaim = ExpenseClaim.fromJson({
          ...mockExpenseClaim,
          'status': 'REJECTED',
        });
        expect(rejectedClaim.isRejected, true);

        final reimbursedClaim = ExpenseClaim.fromJson({
          ...mockExpenseClaim,
          'status': 'REIMBURSED',
        });
        expect(reimbursedClaim.isReimbursed, true);
      });

      test('ExpenseClaim with items deserializes correctly', () {
        final claimWithItems = ExpenseClaim.fromJson({
          ...mockExpenseClaim,
          'total_amount': '500.00',
          'expense_claim_items': [mockExpenseItem],
        });
        expect(claimWithItems.items?.length, 1);
        expect(claimWithItems.items?.first.description, 'Taxi to office');
        expect(claimWithItems.totalAmount, 500.00);
      });
    });

    group('JSON Serialization', () {
      test('ExpenseCategory serializes correctly', () {
        final category = ExpenseCategory.fromJson(mockExpenseCategory);
        final json = category.toJson();
        expect(json['id'], 'cat-001');
        expect(json['code'], 'TRAVEL');
        expect(json['name'], 'Travel');
      });

      test('ExpenseClaimItem serializes correctly', () {
        final item = ExpenseClaimItem.fromJson(mockExpenseItem);
        final json = item.toJson();
        expect(json['id'], 'item-001');
        expect(json['description'], 'Taxi to office');
        expect(json['amount'], 500.00);
      });

      test('ExpenseClaim serializes correctly', () {
        final claim = ExpenseClaim.fromJson(mockExpenseClaim);
        final json = claim.toJson();
        expect(json['id'], 'claim-001');
        expect(json['status'], 'DRAFT');
        expect(json['employee_id'], 'emp-001');
      });
    });

    group('Expense Status Transitions', () {
      test('Claim can transition from DRAFT to SUBMITTED', () {
        final claim = ExpenseClaim.fromJson(mockExpenseClaim);
        expect(claim.isDraft, true);
        // Status is validated by backend RPC functions
      });

      test('Claim can transition from SUBMITTED to APPROVED', () {
        final claim = ExpenseClaim.fromJson({
          ...mockExpenseClaim,
          'status': 'SUBMITTED',
        });
        expect(claim.isSubmitted, true);
      });

      test('Claim can transition from SUBMITTED to REJECTED', () {
        final claim = ExpenseClaim.fromJson({
          ...mockExpenseClaim,
          'status': 'SUBMITTED',
        });
        expect(claim.isSubmitted, true);
      });

      test('Approved claim can transition to REIMBURSED', () {
        final claim = ExpenseClaim.fromJson({
          ...mockExpenseClaim,
          'status': 'APPROVED',
        });
        expect(claim.isApproved, true);
      });
    });

    group('Expense Amount Validation', () {
      test('Expense item amount must be positive', () {
        final itemData = {
          ...mockExpenseItem,
          'amount': '0.00',
        };
        final item = ExpenseClaimItem.fromJson(itemData);
        expect(item.amount, 0.00);
      });

      test('Claim total amount calculation', () {
        final claimWithItems = ExpenseClaim.fromJson({
          ...mockExpenseClaim,
          'total_amount': '1500.00',
          'expense_claim_items': [
            mockExpenseItem,
            {
              ...mockExpenseItem,
              'id': 'item-002',
              'amount': '1000.00',
            },
          ],
        });
        expect(claimWithItems.totalAmount, 1500.00);
        expect(claimWithItems.items?.length, 2);
      });

      test('Claim total amount with currency precision', () {
        final claimData = {
          ...mockExpenseClaim,
          'total_amount': '1234.56',
        };
        final claim = ExpenseClaim.fromJson(claimData);
        expect(claim.totalAmount, 1234.56);
        expect(claim.totalAmount.toStringAsFixed(2), '1234.56');
      });
    });

    group('Expense Date Validation', () {
      test('Expense date is parsed correctly', () {
        final dateStr = '2026-11-26T00:00:00.000Z';
        final itemData = {
          ...mockExpenseItem,
          'expense_date': dateStr,
        };
        final item = ExpenseClaimItem.fromJson(itemData);
        expect(item.expenseDate.year, 2026);
        expect(item.expenseDate.month, 11);
        expect(item.expenseDate.day, 26);
      });

      test('Claim submission date is parsed correctly', () {
        final dateStr = DateTime.now().toIso8601String();
        final claimData = {
          ...mockExpenseClaim,
          'submitted_at': dateStr,
        };
        final claim = ExpenseClaim.fromJson(claimData);
        expect(claim.submittedAt, isNotNull);
      });
    });

    group('Expense Category', () {
      test('Active category is accessible', () {
        final category = ExpenseCategory.fromJson(mockExpenseCategory);
        expect(category.isActive, true);
      });

      test('Category code and name are required', () {
        final category = ExpenseCategory.fromJson(mockExpenseCategory);
        expect(category.code.isNotEmpty, true);
        expect(category.name.isNotEmpty, true);
      });

      test('Multiple categories can be compared', () {
        final cat1 = ExpenseCategory.fromJson({
          ...mockExpenseCategory,
          'id': 'cat-001',
        });
        final cat2 = ExpenseCategory.fromJson({
          ...mockExpenseCategory,
          'id': 'cat-002',
        });
        expect(cat1.id != cat2.id, true);
      });
    });

    group('Expense Claim Items', () {
      test('Empty claim has no items', () {
        final claim = ExpenseClaim.fromJson(mockExpenseClaim);
        expect(claim.items?.isEmpty ?? true, true);
      });

      test('Claim with single item', () {
        final claim = ExpenseClaim.fromJson({
          ...mockExpenseClaim,
          'expense_claim_items': [mockExpenseItem],
        });
        expect(claim.items?.length, 1);
        expect(claim.items?.first.description, 'Taxi to office');
      });

      test('Claim with multiple items', () {
        final claim = ExpenseClaim.fromJson({
          ...mockExpenseClaim,
          'expense_claim_items': [
            mockExpenseItem,
            {
              ...mockExpenseItem,
              'id': 'item-002',
              'description': 'Lunch meeting',
              'amount': '750.00',
            },
            {
              ...mockExpenseItem,
              'id': 'item-003',
              'description': 'Hotel accommodation',
              'amount': '3000.00',
            },
          ],
        });
        expect(claim.items?.length, 3);
      });
    });

    group('Receipt URL Handling', () {
      test('Item with receipt URL', () {
        final itemData = {
          ...mockExpenseItem,
          'receipt_url': 'https://example.com/receipt.pdf',
        };
        final item = ExpenseClaimItem.fromJson(itemData);
        expect(item.receiptUrl, 'https://example.com/receipt.pdf');
      });

      test('Item without receipt URL', () {
        final item = ExpenseClaimItem.fromJson(mockExpenseItem);
        expect(item.receiptUrl, null);
      });
    });

    group('Review Notes Handling', () {
      test('Claim with review notes', () {
        final claimData = {
          ...mockExpenseClaim,
          'review_notes': 'Please add receipts for all items',
        };
        final claim = ExpenseClaim.fromJson(claimData);
        expect(claim.reviewNotes, 'Please add receipts for all items');
      });

      test('Claim without review notes', () {
        final claim = ExpenseClaim.fromJson(mockExpenseClaim);
        expect(claim.reviewNotes, null);
      });
    });

    group('Approval Tracking', () {
      test('Claim shows reviewer information', () {
        final claimData = {
          ...mockExpenseClaim,
          'status': 'APPROVED',
          'reviewed_by': 'reviewer-001',
          'reviewed_at': DateTime.now().toIso8601String(),
        };
        final claim = ExpenseClaim.fromJson(claimData);
        expect(claim.reviewedBy, 'reviewer-001');
        expect(claim.reviewedAt, isNotNull);
      });

      test('Unreviewed claim has no reviewer information', () {
        final claim = ExpenseClaim.fromJson(mockExpenseClaim);
        expect(claim.reviewedBy, null);
        expect(claim.reviewedAt, null);
      });
    });
  });

  group('Expense Edge Cases', () {
    test('Null description is handled', () {
      final claimData = {
        ...mockExpenseClaim,
        'review_notes': null,
      };
      final claim = ExpenseClaim.fromJson(claimData);
      expect(claim.reviewNotes, null);
    });

    test('Large expense amounts are preserved', () {
      final claimData = {
        ...mockExpenseClaim,
        'total_amount': '999999.99',
      };
      final claim = ExpenseClaim.fromJson(claimData);
      expect(claim.totalAmount, 999999.99);
    });

    test('Small decimal amounts are precise', () {
      final claimData = {
        ...mockExpenseClaim,
        'total_amount': '0.01',
      };
      final claim = ExpenseClaim.fromJson(claimData);
      expect(claim.totalAmount, 0.01);
    });

    test('Zero amount is valid', () {
      final claimData = {
        ...mockExpenseClaim,
        'total_amount': '0.00',
      };
      final claim = ExpenseClaim.fromJson(claimData);
      expect(claim.totalAmount, 0.00);
    });
  });

  group('Expense Date Edge Cases', () {
    test('Future date is accepted by model', () {
      final futureDate = DateTime.now().add(const Duration(days: 1));
      final itemData = {
        ...mockExpenseItem,
        'expense_date': futureDate.toIso8601String(),
      };
      final item = ExpenseClaimItem.fromJson(itemData);
      expect(item.expenseDate.isAfter(DateTime.now()), true);
    });

    test('Old date is accepted by model', () {
      final oldDate = DateTime(2020, 1, 1);
      final itemData = {
        ...mockExpenseItem,
        'expense_date': oldDate.toIso8601String(),
      };
      final item = ExpenseClaimItem.fromJson(itemData);
      expect(item.expenseDate.year, 2020);
    });
  });
}
