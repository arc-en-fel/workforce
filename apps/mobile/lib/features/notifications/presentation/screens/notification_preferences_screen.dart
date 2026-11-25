import 'package:flutter/material.dart';
import '../../../workspace/domain/models.dart';

class NotificationPreferencesScreen extends StatefulWidget {
  final Membership membership;

  const NotificationPreferencesScreen({
    super.key,
    required this.membership,
  });

  @override
  State<NotificationPreferencesScreen> createState() =>
      _NotificationPreferencesScreenState();
}

class _NotificationPreferencesScreenState
    extends State<NotificationPreferencesScreen> {
  // Notification preferences state
  final Map<String, Map<String, bool>> _preferences = {
    'ATTENDANCE_REMINDER': {
      'IN_APP': true,
      'PUSH': true,
      'EMAIL': false,
    },
    'LEAVE_APPROVAL': {
      'IN_APP': true,
      'PUSH': true,
      'EMAIL': true,
    },
    'LEAVE_REJECTION': {
      'IN_APP': true,
      'PUSH': true,
      'EMAIL': true,
    },
    'ADVANCE_APPROVED': {
      'IN_APP': true,
      'PUSH': true,
      'EMAIL': true,
    },
    'ADVANCE_REJECTED': {
      'IN_APP': true,
      'PUSH': true,
      'EMAIL': true,
    },
    'ADVANCE_DISBURSED': {
      'IN_APP': true,
      'PUSH': true,
      'EMAIL': true,
    },
    'LOAN_APPROVED': {
      'IN_APP': true,
      'PUSH': true,
      'EMAIL': true,
    },
    'LOAN_REJECTED': {
      'IN_APP': true,
      'PUSH': true,
      'EMAIL': true,
    },
    'EXPENSE_APPROVED': {
      'IN_APP': true,
      'PUSH': true,
      'EMAIL': true,
    },
    'EXPENSE_REJECTED': {
      'IN_APP': true,
      'PUSH': true,
      'EMAIL': true,
    },
    'PAYROLL_READY': {
      'IN_APP': true,
      'PUSH': true,
      'EMAIL': true,
    },
    'PAYSLIP_GENERATED': {
      'IN_APP': true,
      'PUSH': false,
      'EMAIL': true,
    },
    'ANNOUNCEMENT': {
      'IN_APP': true,
      'PUSH': true,
      'EMAIL': false,
    },
  };

  bool _allInApp = true;
  bool _allPush = true;
  bool _allEmail = true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notification Preferences'),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            // Global preferences
            Padding(
              padding: const EdgeInsets.all(16),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Global Settings',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 16),
                      SwitchListTile(
                        title: const Text('All In-App Notifications'),
                        value: _allInApp,
                        onChanged: (value) {
                          setState(() {
                            _allInApp = value;
                            for (final type in _preferences.keys) {
                              _preferences[type]!['IN_APP'] = value;
                            }
                          });
                        },
                      ),
                      SwitchListTile(
                        title: const Text('All Push Notifications'),
                        subtitle: const Text('Requires device registration'),
                        value: _allPush,
                        onChanged: (value) {
                          setState(() {
                            _allPush = value;
                            for (final type in _preferences.keys) {
                              _preferences[type]!['PUSH'] = value;
                            }
                          });
                        },
                      ),
                      SwitchListTile(
                        title: const Text('All Email Notifications'),
                        subtitle: const Text('Sent to your email address'),
                        value: _allEmail,
                        onChanged: (value) {
                          setState(() {
                            _allEmail = value;
                            for (final type in _preferences.keys) {
                              _preferences[type]!['EMAIL'] = value;
                            }
                          });
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // Per-notification preferences
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Notification Types',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  ..._preferences.entries.map((entry) {
                    final type = entry.key;
                    final channels = entry.value;
                    return _buildNotificationTypeCard(type, channels);
                  }),
                ],
              ),
            ),
            // Save button
            Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton(
                onPressed: _savePreferences,
                child: const Text('Save Preferences'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNotificationTypeCard(String type, Map<String, bool> channels) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ExpansionTile(
        title: Text(
          type.replaceAll('_', ' '),
          style: Theme.of(context).textTheme.titleSmall,
        ),
        initiallyExpanded: false,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('In-App'),
                  subtitle: const Text('See in notification center'),
                  value: channels['IN_APP'] ?? true,
                  contentPadding: EdgeInsets.zero,
                  onChanged: (value) {
                    setState(() {
                      channels['IN_APP'] = value;
                      _updateGlobalFlags();
                    });
                  },
                ),
                SwitchListTile(
                  title: const Text('Push Notification'),
                  subtitle: const Text('Mobile device alert'),
                  value: channels['PUSH'] ?? false,
                  contentPadding: EdgeInsets.zero,
                  onChanged: (value) {
                    setState(() {
                      channels['PUSH'] = value;
                      _updateGlobalFlags();
                    });
                  },
                ),
                SwitchListTile(
                  title: const Text('Email'),
                  subtitle: const Text('Sent to your email address'),
                  value: channels['EMAIL'] ?? false,
                  contentPadding: EdgeInsets.zero,
                  onChanged: (value) {
                    setState(() {
                      channels['EMAIL'] = value;
                      _updateGlobalFlags();
                    });
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _updateGlobalFlags() {
    _allInApp = _preferences.values.every((p) => p['IN_APP'] == true);
    _allPush = _preferences.values.every((p) => p['PUSH'] == true);
    _allEmail = _preferences.values.every((p) => p['EMAIL'] == true);
  }

  Future<void> _savePreferences() async {
    // TODO: Save preferences to backend via RPC
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Notification preferences saved'),
        duration: Duration(seconds: 2),
      ),
    );
  }
}
