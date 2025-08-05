import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import '../providers/auth_provider.dart';
import '../models/health_data.dart';
import '../services/local_storage_service.dart';

class UserProfileScreen extends StatefulWidget {
  const UserProfileScreen({super.key});

  @override
  State<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends State<UserProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _ageController = TextEditingController();
  final _weightController = TextEditingController();
  final _heightController = TextEditingController();
  String _selectedGender = 'Male';
  bool _isLoading = false;
  UserProfile? _currentProfile;
  File? _profileImage;
  final ImagePicker _picker = ImagePicker();

  final List<String> _genderOptions = ['Male', 'Female', 'Other'];

  @override
  void initState() {
    super.initState();
    _loadUserProfile();
  }

  @override
  void dispose() {
    _ageController.dispose();
    _weightController.dispose();
    _heightController.dispose();
    super.dispose();
  }

  Future<void> _loadUserProfile() async {
    final authProvider = context.read<AuthProvider>();
    final user = authProvider.user;

    if (user != null) {
      print('UserProfileScreen: Loading profile for user: ${user.uid}');
      final profile = await LocalStorageService().getUserPersonalProfile(
        user.uid,
      );
      if (profile != null) {
        print(
          'UserProfileScreen: Profile found, photoPath: ${profile.photoPath}',
        );
        setState(() {
          _currentProfile = profile;
          _ageController.text = profile.age?.toString() ?? '';
          _weightController.text = profile.weight?.toString() ?? '';
          _heightController.text = profile.height?.toString() ?? '';
          _selectedGender = profile.gender ?? 'Male';
        });

        // Load profile photo if exists
        if (profile.photoPath != null) {
          print(
            'UserProfileScreen: Loading profile photo from: ${profile.photoPath}',
          );
          final photoFile = await LocalStorageService().getProfilePhoto(
            profile.photoPath!,
          );
          if (photoFile != null) {
            print('UserProfileScreen: Profile photo loaded successfully');
            setState(() {
              _profileImage = photoFile;
            });
          } else {
            print('UserProfileScreen: Failed to load profile photo');
          }
        } else {
          print('UserProfileScreen: No photo path in profile');
        }
      } else {
        print('UserProfileScreen: No profile found for user');
      }
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final XFile? image = await _picker.pickImage(
        source: source,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 80,
      );

      if (image != null) {
        setState(() {
          _profileImage = File(image.path);
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error picking image: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _showImagePickerDialog() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF2C2C3B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[600],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Choose Photo',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _buildImageOption(
                  icon: Icons.camera_alt,
                  label: 'Camera',
                  onTap: () {
                    Navigator.pop(context);
                    _pickImage(ImageSource.camera);
                  },
                ),
                _buildImageOption(
                  icon: Icons.photo_library,
                  label: 'Gallery',
                  onTap: () {
                    Navigator.pop(context);
                    _pickImage(ImageSource.gallery);
                  },
                ),
                if (_profileImage != null)
                  _buildImageOption(
                    icon: Icons.delete,
                    label: 'Remove',
                    onTap: () {
                      Navigator.pop(context);
                      _removePhoto();
                    },
                  ),
              ],
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  void _removePhoto() async {
    // Delete the saved photo file if it exists
    if (_currentProfile?.photoPath != null) {
      await LocalStorageService().deleteProfilePhoto(
        _currentProfile!.photoPath!,
      );
    }

    setState(() {
      _profileImage = null;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Profile photo removed'),
        backgroundColor: Color(0xFF4ECDC4),
      ),
    );
  }

  Widget _buildImageOption({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 100,
        height: 100,
        decoration: BoxDecoration(
          color: const Color(0xFF1A1A2E),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF4ECDC4), width: 1),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: const Color(0xFF4ECDC4), size: 32),
            const SizedBox(height: 8),
            Text(
              label,
              style: const TextStyle(color: Colors.white, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _saveProfile() async {
    print('UserProfileScreen: _saveProfile called');
    print('UserProfileScreen: Form validation result: ${_formKey.currentState?.validate()}');
    print('UserProfileScreen: Age controller text: "${_ageController.text}"');
    print('UserProfileScreen: Weight controller text: "${_weightController.text}"');
    print('UserProfileScreen: Height controller text: "${_heightController.text}"');
    
    if (!_formKey.currentState!.validate()) {
      print('UserProfileScreen: Form validation failed');
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final authProvider = context.read<AuthProvider>();
      final user = authProvider.user;

      if (user != null) {
        String? photoPath;

        // Save profile photo if selected
        if (_profileImage != null) {
          print('UserProfileScreen: Saving profile photo...');
          photoPath = await LocalStorageService().saveProfilePhoto(
            _profileImage!,
            user.uid,
          );
          print('UserProfileScreen: Photo saved to path: $photoPath');
        } else {
          print('UserProfileScreen: No profile photo to save');
        }

        // Delete old photo if user removed it
        if (_currentProfile?.photoPath != null && _profileImage == null) {
          print(
            'UserProfileScreen: Deleting old photo: ${_currentProfile!.photoPath}',
          );
          await LocalStorageService().deleteProfilePhoto(
            _currentProfile!.photoPath!,
          );
        }

        final age = int.tryParse(_ageController.text);
        final weight = double.tryParse(_weightController.text);
        final height = double.tryParse(_heightController.text);
        
        print('UserProfileScreen: Parsed values - age: $age, weight: $weight, height: $height');

        final profile = UserProfile(
          userId: user.uid,
          age: age,
          gender: _selectedGender,
          weight: weight,
          height: height,
          photoPath: photoPath,
          lastUpdated: DateTime.now(),
        );

        print('UserProfileScreen: Creating profile with - age: ${profile.age}, weight: ${profile.weight}, height: ${profile.height}, gender: ${profile.gender}');
        print('UserProfileScreen: Saving profile with photoPath: $photoPath');
        await LocalStorageService().saveUserPersonalProfile(profile);
        print('UserProfileScreen: Profile saved successfully');

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Profile saved successfully'),
              backgroundColor: Color(0xFF4ECDC4),
            ),
          );
          Navigator.of(context).pop();
        }
      }
    } catch (e) {
      print('UserProfileScreen: Error saving profile: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error saving profile: $e'),
            backgroundColor: Colors.red,
          ),
        );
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
      backgroundColor: const Color(0xFF1A1A2E),
      appBar: AppBar(
        title: const Text(
          'User Profile',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        backgroundColor: const Color(0xFF1A1A2E),
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Profile Picture Section
              Center(
                child: Column(
                  children: [
                    GestureDetector(
                      onTap: _showImagePickerDialog,
                      child: Container(
                        width: 100,
                        height: 100,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFF2C2C3B),
                          border: Border.all(
                            color: const Color(0xFF4ECDC4),
                            width: 2,
                          ),
                        ),
                        child: _profileImage != null
                            ? ClipOval(
                                child: Image.file(
                                  _profileImage!,
                                  width: 100,
                                  height: 100,
                                  fit: BoxFit.cover,
                                ),
                              )
                            : const Icon(
                                Icons.camera_alt,
                                color: Color(0xFF4ECDC4),
                                size: 40,
                              ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Add Photo',
                      style: TextStyle(
                        color: Color(0xFF4ECDC4),
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),

              // Age Input
              _buildInputField(
                label: 'Age',
                controller: _ageController,
                hintText: 'Enter age years',
                keyboardType: TextInputType.number,
                validator: (value) {
                  if (value != null && value.isNotEmpty) {
                    final age = int.tryParse(value);
                    if (age == null || age < 1 || age > 120) {
                      return 'Please enter a valid age (1-120)';
                    }
                  }
                  return null;
                },
              ),
              const SizedBox(height: 20),

              // Gender Selection
              _buildGenderSelection(),
              const SizedBox(height: 20),

              // Weight Input
              _buildInputField(
                label: 'Weight',
                controller: _weightController,
                hintText: 'Enter weight kg',
                keyboardType: TextInputType.number,
                suffixText: 'kg',
                validator: (value) {
                  if (value != null && value.isNotEmpty) {
                    final weight = double.tryParse(value);
                    if (weight == null || weight < 20 || weight > 300) {
                      return 'Please enter a valid weight (20-300 kg)';
                    }
                  }
                  return null;
                },
              ),
              const SizedBox(height: 20),

              // Height Input
              _buildInputField(
                label: 'Height',
                controller: _heightController,
                hintText: 'Enter height cm',
                keyboardType: TextInputType.number,
                suffixText: 'cm',
                validator: (value) {
                  if (value != null && value.isNotEmpty) {
                    final height = double.tryParse(value);
                    if (height == null || height < 100 || height > 250) {
                      return 'Please enter a valid height (100-250 cm)';
                    }
                  }
                  return null;
                },
              ),
              const SizedBox(height: 24),

              // Information Text
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF2C2C3B),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'This information will be stored locally on your device.',
                  style: TextStyle(color: Colors.white70, fontSize: 14),
                ),
              ),
              const SizedBox(height: 32),

              // Save Button
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _saveProfile,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF4ECDC4),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  child: _isLoading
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
                          'Save Profile',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInputField({
    required String label,
    required TextEditingController controller,
    required String hintText,
    TextInputType? keyboardType,
    String? suffixText,
    String? Function(String?)? validator,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          validator: validator,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: hintText,
            hintStyle: const TextStyle(color: Colors.white54),
            suffixText: suffixText,
            suffixStyle: const TextStyle(color: Colors.white70),
            filled: true,
            fillColor: const Color(0xFF2C2C3B),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFF4ECDC4), width: 2),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Colors.red, width: 2),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 16,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGenderSelection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Gender',
          style: TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFF2C2C3B),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: _genderOptions.map((gender) {
              final isSelected = _selectedGender == gender;
              return Expanded(
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      _selectedGender = gender;
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? const Color(0xFF4ECDC4)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      gender,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: isSelected ? Colors.white : Colors.white70,
                        fontSize: 16,
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}
