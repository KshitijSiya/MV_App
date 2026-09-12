import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:mv_app/core/services/update_service.dart';
import 'package:mv_app/features/auth/services/auth_service.dart';
import 'package:mv_app/features/auth/models/user_model.dart';
import 'package:mv_app/features/more/providers/theme_provider.dart';
import 'package:mv_app/features/hub/screens/global_vendors_screen.dart';
import 'package:mv_app/features/hub/screens/member_directory_screen.dart';
import 'package:mv_app/features/admin/screens/admin_panel_screen.dart';
import 'package:mv_app/features/finance/screens/dashboard_screen.dart';
import 'package:intl/intl.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final AuthService _authService = AuthService();

  Future<void> _showLogoutConfirmation() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Logout'),
        content: const Text('Are you sure you want to logout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Logout'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      DashboardScreen.resetAutoOpen();
      // Pop all pushed screens to return cleanly to root AuthGate
      Navigator.of(context).popUntil((route) => route.isFirst);
      await _authService.signOut();
    }
  }

  Color _getRoleColor(String role) {
    switch (role) {
      case 'Admin':
        return Colors.deepPurple;
      case 'Member':
        return Colors.blue;
      case 'Viewer':
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile & Settings'),
      ),
      body: StreamBuilder<UserModel?>(
        stream: _authService.getCurrentUserStream(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final user = snapshot.data;
          if (user == null) {
            return const Center(child: Text('Not logged in'));
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Profile Section
              _buildProfileSection(user),
              const SizedBox(height: 24),

              // Admin Panel (Admins only)
              if (user.role == 'Admin') ...[
                _buildAdminPanelSection(),
                const SizedBox(height: 24),
              ],

              // Theme Toggle
              _buildThemeSection(),
              const SizedBox(height: 24),
              
              // Committee & Member Directory
              _buildMemberDirectorySection(),
              const SizedBox(height: 24),

              // Global Vendor Directory
              _buildVendorDirectorySection(),
              const SizedBox(height: 24),
              
              // About Section
              _buildAboutSection(),
              const SizedBox(height: 24),

              // Download / Update App Card
              _buildDownloadAppSection(),
              const SizedBox(height: 24),

              // Logout Button
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _showLogoutConfirmation,
                  icon: const Icon(Icons.logout, color: Colors.red),
                  label: const Text('Logout', style: TextStyle(color: Colors.red)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    side: const BorderSide(color: Colors.red),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildProfileSection(UserModel user) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                // Avatar with first letter
                CircleAvatar(
                  radius: 32,
                  backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                  child: Text(
                    user.username.isNotEmpty ? user.username[0].toUpperCase() : 'U',
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user.username,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: _getRoleColor(user.role).withOpacity(0.2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          user.role,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: _getRoleColor(user.role),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            // Email
            _buildProfileRow(Icons.email, 'Email', user.email),
            const SizedBox(height: 12),
            // Joined date
            _buildProfileRow(
              Icons.calendar_today,
              'Member since',
              DateFormat('MMM dd, yyyy').format(user.createdAt),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileRow(IconData icon, String label, String value) {
    return Row(
      children: [
        Icon(icon, size: 20, color: Colors.grey),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  color: Colors.grey,
                ),
              ),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMemberDirectorySection() {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.groups_outlined, color: Colors.indigo),
        title: const Text('Committee & Member Directory', style: TextStyle(fontWeight: FontWeight.bold)),
        subtitle: const Text('Society committee & resident contacts'),
        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const MemberDirectoryScreen()),
          );
        },
      ),
    );
  }

  Widget _buildVendorDirectorySection() {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.contact_phone, color: Colors.teal),
        title: const Text('Global Vendor Directory', style: TextStyle(fontWeight: FontWeight.bold)),
        subtitle: const Text('Manage all your contacts'),
        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const GlobalVendorsScreen()),
          );
        },
      ),
    );
  }

  Widget _buildThemeSection() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Theme',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 16),
            _buildThemeSegmentedControl(),
          ],
        ),
      ),
    );
  }

  Widget _buildThemeSegmentedControl() {
    final themeProvider = Provider.of<ThemeProvider>(context);

    return SegmentedButton<ThemeMode>(
      segments: const [
        ButtonSegment(
          value: ThemeMode.system,
          label: Text('System'),
          icon: Icon(Icons.brightness_auto),
        ),
        ButtonSegment(
          value: ThemeMode.light,
          label: Text('Light'),
          icon: Icon(Icons.light_mode),
        ),
        ButtonSegment(
          value: ThemeMode.dark,
          label: Text('Dark'),
          icon: Icon(Icons.dark_mode),
        ),
      ],
      selected: {themeProvider.themeMode},
      onSelectionChanged: (Set<ThemeMode> selected) {
        if (selected.isNotEmpty) {
          themeProvider.setThemeMode(selected.first);
        }
      },
    );
  }

  Widget _buildAdminPanelSection() {
    return Card(
      color: Colors.deepPurple.withOpacity(0.1),
      child: ListTile(
        leading: const Icon(Icons.admin_panel_settings, color: Colors.deepPurple, size: 28),
        title: const Text(
          'Admin Management',
          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.deepPurple),
        ),
        subtitle: const Text('Manage user roles and review soft-deleted receipts in Trash'),
        trailing: const Icon(Icons.chevron_right, color: Colors.deepPurple),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => const AdminPanelScreen(),
            ),
          );
        },
      ),
    );
  }

  Widget _buildAboutSection() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'About MV Sync',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 10),
            const Text(
              'MV Sync helps you manage group finances for festivals, trips, and events with your friends. Track expenses, manage funds, and stay accountable - all in one place.',
              style: TextStyle(height: 1.5),
            ),
            const Divider(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Version: v3.8',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                Text(
                  DateFormat('MMMM yyyy').format(DateTime.now()),
                  style: const TextStyle(color: Colors.grey, fontSize: 13),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text('Made with ', style: TextStyle(fontSize: 13)),
                Icon(Icons.favorite, size: 15, color: Colors.red.shade400),
                const Text(' by Kshitij Siya', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDownloadAppSection() {
    return Card(
      color: Theme.of(context).colorScheme.primaryContainer.withOpacity(0.4),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                const Icon(
                  Icons.android,
                  color: Colors.green,
                  size: 28,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Get the Latest Android App',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Download or update the latest MV Sync Android APK.',
                        style: TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () async {
                  final config = await UpdateService().getUpdateConfig();
                  final url = config?.updateUrl ?? '';
                  if (url.isNotEmpty) {
                    final uri = Uri.parse(url);
                    if (await canLaunchUrl(uri)) {
                      await launchUrl(uri, mode: LaunchMode.externalApplication);
                      return;
                    }
                  }
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('APK download link is coming soon!')),
                    );
                  }
                },
                icon: const Icon(Icons.download),
                label: const Text('Download Android APK'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
