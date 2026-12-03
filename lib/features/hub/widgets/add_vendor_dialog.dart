// lib/features/hub/widgets/add_vendor_dialog.dart

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:mv_app/core/constants/app_limits.dart';
import 'package:mv_app/core/providers/current_user_provider.dart';
import 'package:mv_app/core/services/safe_save.dart';
import 'package:mv_app/core/widgets/async_action_button.dart';
import 'package:mv_app/features/hub/models/vendor_model.dart';
import 'package:mv_app/features/hub/services/hub_service.dart';
import 'package:provider/provider.dart';

/// The "Add Vendor" dialog, used by the global vendor directory and the
/// festival Hub tab (vendors are global).
void showAddVendorDialog(BuildContext context) {
  final nameController = TextEditingController();
  final phoneController = TextEditingController();
  final hubService = HubService();

  Future<void> importContact(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    if (kIsWeb) {
      messenger.showSnackBar(const SnackBar(content: Text('Contact picker not available on Web')));
      return;
    }

    final hasPerm = await FlutterContacts.permissions.has(PermissionType.read);
    if (!hasPerm) {
      final status = await FlutterContacts.permissions.request(PermissionType.read);
      if (status.name != 'granted' && status.name != 'limited') {
        messenger.showSnackBar(const SnackBar(content: Text('Contacts permission denied')));
        return;
      }
    }

    try {
      final contact = await FlutterContacts.native.showPicker(properties: {ContactProperty.phone});
      if (contact != null) {
        final name = contact.displayName ?? '';
        nameController.text =
            name.length > AppLimits.maxNameLength ? name.substring(0, AppLimits.maxNameLength) : name;
        if (contact.phones.isNotEmpty) {
          String p = contact.phones.first.number.replaceAll(RegExp(r'[^0-9]'), '');
          if (p.length > AppLimits.phoneDigits) p = p.substring(p.length - AppLimits.phoneDigits);
          phoneController.text = p;
        }
      }
    } catch (e) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not open contacts. Please type the details.')));
    }
  }

  showDialog(
    context: context,
    builder: (ctx) {
      Future<void> save() async {
        final name = nameController.text.trim();
        final phone = phoneController.text.trim();
        if (name.isEmpty || phone.isEmpty) {
          ScaffoldMessenger.of(ctx).showSnackBar(
            const SnackBar(content: Text('Please enter a name and a phone number.')),
          );
          return;
        }

        if (phone.length < AppLimits.phoneDigits) {
          final confirmed = await showDialog<bool>(
            context: ctx,
            builder: (confirmCtx) => AlertDialog(
              title: const Text('Short Phone Number'),
              content: const Text('This phone number is less than 10 digits. Are you sure you want to save it?'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(confirmCtx, false), child: const Text('Cancel')),
                TextButton(onPressed: () => Navigator.pop(confirmCtx, true), child: const Text('Yes, Save')),
              ],
            ),
          );
          if (confirmed != true || !ctx.mounted) return;
        }

        final user = ctx.read<CurrentUserProvider>();
        final ok = await runSafeSave(
          ctx,
          () => hubService.addGlobalVendor(
            VendorModel(
              id: '',
              name: name,
              phone: phone,
              notes: '',
              createdBy: user.uidOrEmpty,
              creatorName: user.username,
              createdAt: DateTime.now(),
            ),
          ),
        );
        if (ok && ctx.mounted) Navigator.pop(ctx);
      }

      return AlertDialog(
        title: const Text('Add Vendor'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: InputDecoration(
                  labelText: 'Vendor Name',
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.contact_phone),
                    tooltip: 'Import from Contacts',
                    onPressed: () => importContact(ctx),
                  ),
                ),
                autofocus: true,
                inputFormatters: [LengthLimitingTextInputFormatter(AppLimits.maxNameLength)],
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: phoneController,
                decoration: const InputDecoration(labelText: 'Phone Number (10 digits)'),
                keyboardType: TextInputType.phone,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(AppLimits.phoneDigits),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          AsyncActionButton(label: 'Add', onPressed: save),
        ],
      );
    },
  );
}
