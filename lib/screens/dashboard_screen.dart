import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../providers/bluetooth_provider.dart';
import 'auth_screen.dart';
import 'connect_modal.dart';
import 'device_management_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      body: Consumer<AuthProvider>(
        builder: (context, authProvider, child) {
          if (!authProvider.isAuthenticated) {
            return const AuthScreen();
          }

          return _buildDashboard(authProvider);
        },
      ),
      bottomNavigationBar: _buildBottomNavigationBar(),
    );
  }

  Widget _buildDashboard(AuthProvider authProvider) {
    return SafeArea(
      child: Column(
        children: [
          _buildHeader(authProvider),
          Expanded(
            child: IndexedStack(
              index: _selectedIndex,
              children: [
                _buildHomeTab(),
                _buildHealthTab(),
                _buildSettingsTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(AuthProvider authProvider) {
    final user = authProvider.user;
    final String userName = user?.displayName ?? 'User';
    final String userEmail = user?.email ?? '';
    final String userPhotoUrl = user?.photoURL ?? '';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF4ECDC4), Color(0xFF44A08D)],
        ),
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(30),
          bottomRight: Radius.circular(30),
        ),
      ),
      child: Row(
        children: [
          // User avatar
          CircleAvatar(
            radius: 25,
            backgroundColor: Colors.white,
            backgroundImage: userPhotoUrl.isNotEmpty
                ? NetworkImage(userPhotoUrl)
                : null,
            child: userPhotoUrl.isEmpty
                ? Text(
                    userName.isNotEmpty
                        ? userName.substring(0, 1).toUpperCase()
                        : 'U',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF4ECDC4),
                    ),
                  )
                : null,
          ),
          const SizedBox(width: 15),
          // User info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Welcome back,',
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.white.withOpacity(0.8),
                  ),
                ),
                Text(
                  userName,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                if (userEmail.isNotEmpty)
                  Text(
                    userEmail,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withOpacity(0.7),
                    ),
                  ),
              ],
            ),
          ),
          // Notifications
          IconButton(
            onPressed: () {
              // TODO: Implement notifications
            },
            icon: const Icon(
              Icons.notifications_outlined,
              color: Colors.white,
              size: 28,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHomeTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildRingStatus(),
          const SizedBox(height: 30),
          _buildQuickStats(),
          const SizedBox(height: 30),
          _buildRecentActivity(),
        ],
      ),
    );
  }

  Widget _buildRingStatus() {
    return Consumer<BluetoothProvider>(
      builder: (context, bluetoothProvider, child) {
        final isConnected = bluetoothProvider.isConnected;
        final isConnecting = bluetoothProvider.isConnecting;
        final deviceName =
            bluetoothProvider.connectedDeviceName ?? 'LinkHealth Ring';
        final batteryLevel = bluetoothProvider.connectedDeviceBattery;
        final lastSync = bluetoothProvider.getTimeSinceLastSync();

        return Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.05),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isConnected
                  ? const Color(0xFF4ECDC4).withOpacity(0.3)
                  : Colors.white.withOpacity(0.1),
              width: isConnected ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              // App logo with status
              Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: isConnected
                          ? const Color(0xFF4ECDC4).withOpacity(0.3)
                          : Colors.white.withOpacity(0.1),
                      blurRadius: 15,
                      spreadRadius: 3,
                    ),
                  ],
                ),
                child: ClipOval(
                  child: Image.asset(
                    isConnected
                        ? 'assets/icons/cyan-green.png'
                        : 'assets/icons/cyan-outlined.png',
                    width: 100,
                    height: 100,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              const SizedBox(height: 15),
              Text(
                isConnected ? deviceName : 'LinkHealth Ring',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isConnected ? Colors.white : Colors.white70,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                isConnected
                    ? 'Battery: ${batteryLevel}% • Last sync: $lastSync'
                    : 'Not connected',
                style: TextStyle(
                  fontSize: 14,
                  color: isConnected
                      ? Colors.white.withOpacity(0.7)
                      : Colors.white.withOpacity(0.5),
                ),
              ),
              const SizedBox(height: 15),
              if (isConnecting) ...[
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      Color(0xFF4ECDC4),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Connecting...',
                  style: TextStyle(fontSize: 12, color: Color(0xFF4ECDC4)),
                ),
              ] else ...[
                ElevatedButton.icon(
                  onPressed: () {
                    if (isConnected) {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (context) => const DeviceManagementScreen(),
                        ),
                      );
                    } else {
                      showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        builder: (context) => const ConnectModal(),
                      );
                    }
                  },
                  icon: Icon(
                    isConnected ? Icons.bluetooth_connected : Icons.bluetooth,
                    size: 18,
                  ),
                  label: Text(
                    isConnected ? 'Manage Connection' : 'Connect Ring',
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isConnected
                        ? Colors.white.withOpacity(0.1)
                        : const Color(0xFF4ECDC4),
                    foregroundColor: isConnected ? Colors.white : Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(25),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildQuickStats() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Today\'s Summary',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 15),
        Row(
          children: [
            Expanded(
              child: _buildStatCard('Steps', '8,432', Icons.directions_walk),
            ),
            const SizedBox(width: 15),
            Expanded(
              child: _buildStatCard(
                'Calories',
                '456',
                Icons.local_fire_department,
              ),
            ),
          ],
        ),
        const SizedBox(height: 15),
        Row(
          children: [
            Expanded(child: _buildStatCard('Heart Rate', '72', Icons.favorite)),
            const SizedBox(width: 15),
            Expanded(child: _buildStatCard('Sleep', '7.5h', Icons.bedtime)),
          ],
        ),
      ],
    );
  }

  Widget _buildStatCard(String title, String value, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFF4ECDC4).withOpacity(0.3)),
      ),
      child: Column(
        children: [
          Icon(icon, color: const Color(0xFF4ECDC4), size: 30),
          const SizedBox(height: 10),
          Text(
            value,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            title,
            style: TextStyle(
              fontSize: 14,
              color: Colors.white.withOpacity(0.7),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentActivity() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Recent Activity',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 15),
        Container(
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.05),
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: const Color(0xFF4ECDC4).withOpacity(0.3)),
          ),
          child: Column(
            children: [
              _buildActivityItem('Morning Walk', '8:30 AM', '2.5 km'),
              _buildActivityItem('Heart Rate Alert', '10:15 AM', 'High'),
              _buildActivityItem('Workout Complete', '6:00 PM', '45 min'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildActivityItem(String title, String time, String detail) {
    return Padding(
      padding: const EdgeInsets.all(15),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: const Color(0xFF4ECDC4).withOpacity(0.2),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.fitness_center,
              color: Color(0xFF4ECDC4),
              size: 20,
            ),
          ),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: Colors.white,
                  ),
                ),
                Text(
                  time,
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.white.withOpacity(0.7),
                  ),
                ),
              ],
            ),
          ),
          Text(
            detail,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: Color(0xFF4ECDC4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHealthTab() {
    return const Center(
      child: Text(
        'Health Analytics',
        style: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      ),
    );
  }

  Widget _buildSettingsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Settings',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 20),
          _buildSettingsSection(),
          const SizedBox(height: 20),
          _buildSignOutButton(),
        ],
      ),
    );
  }

  Widget _buildSettingsSection() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFF4ECDC4).withOpacity(0.3)),
      ),
      child: Column(
        children: [
          _buildSettingsItem('Profile', Icons.person, () {}),
          _buildSettingsItem('Notifications', Icons.notifications, () {}),
          _buildSettingsItem('Privacy', Icons.security, () {}),
          _buildSettingsItem('Help & Support', Icons.help, () {}),
          _buildSettingsItem('About', Icons.info, () {}),
          _buildSettingsItem('Debug Bluetooth', Icons.bluetooth, () async {
            final bluetoothProvider = context.read<BluetoothProvider>();
            final result = await bluetoothProvider.bluetoothService
                .testPlugin();
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Plugin test result: $result'),
                  backgroundColor: result != null ? Colors.green : Colors.red,
                ),
              );
            }
          }),
        ],
      ),
    );
  }

  Widget _buildSettingsItem(String title, IconData icon, VoidCallback onTap) {
    return ListTile(
      leading: title == 'About'
          ? Container(
              width: 24,
              height: 24,
              child: ClipOval(
                child: Image.asset(
                  'assets/icons/cyan-green.png',
                  width: 24,
                  height: 24,
                  fit: BoxFit.cover,
                ),
              ),
            )
          : Icon(icon, color: const Color(0xFF4ECDC4)),
      title: Text(
        title,
        style: const TextStyle(color: Colors.white, fontSize: 16),
      ),
      trailing: const Icon(
        Icons.arrow_forward_ios,
        color: Color(0xFF4ECDC4),
        size: 16,
      ),
      onTap: onTap,
    );
  }

  Widget _buildSignOutButton() {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: () => _showSignOutDialog(),
        icon: const Icon(Icons.logout),
        label: const Text('Sign Out'),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.red.withOpacity(0.8),
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 15),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomNavigationBar() {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A2E),
        border: Border(
          top: BorderSide(
            color: const Color(0xFF4ECDC4).withOpacity(0.3),
            width: 1,
          ),
        ),
      ),
      child: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: (index) {
          setState(() {
            _selectedIndex = index;
          });
        },
        type: BottomNavigationBarType.fixed,
        backgroundColor: Colors.transparent,
        selectedItemColor: const Color(0xFF4ECDC4),
        unselectedItemColor: Colors.white.withOpacity(0.5),
        elevation: 0,
        items: [
          const BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
          const BottomNavigationBarItem(
            icon: Icon(Icons.favorite),
            label: 'Health',
          ),
          BottomNavigationBarItem(
            icon: Container(
              width: 24,
              height: 24,
              child: ClipOval(
                child: Image.asset(
                  'assets/icons/cyan-green.png',
                  width: 24,
                  height: 24,
                  fit: BoxFit.cover,
                ),
              ),
            ),
            label: 'Settings',
          ),
        ],
      ),
    );
  }

  void _showSignOutDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        title: const Text('Sign Out', style: TextStyle(color: Colors.white)),
        content: const Text(
          'Are you sure you want to sign out?',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text(
              'Cancel',
              style: TextStyle(color: Color(0xFF4ECDC4)),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.of(context).pop();
              await context.read<AuthProvider>().signOut();
              if (mounted) {
                Navigator.of(context).pushReplacement(
                  MaterialPageRoute(builder: (context) => const AuthScreen()),
                );
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
  }
}
