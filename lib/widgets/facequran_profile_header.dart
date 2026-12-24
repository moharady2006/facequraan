import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FaceQuranProfileHeader extends StatefulWidget {
  final String? Function()? backupJsonProvider;
  final VoidCallback? onProfileUpdated;

  const FaceQuranProfileHeader({
    super.key,
    this.backupJsonProvider,
    this.onProfileUpdated,
  });

  @override
  State<FaceQuranProfileHeader> createState() => _FaceQuranProfileHeaderState();
}

class _FaceQuranProfileHeaderState extends State<FaceQuranProfileHeader> {
  static const _kAvatarPath = 'facequran_avatar_path_v1';
  static const _kRecoveryEmail = 'facequran_recovery_email_v1';

  File? _avatarFile;
  String _email = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final prefs = await SharedPreferences.getInstance();
    final path = prefs.getString(_kAvatarPath);
    final email = prefs.getString(_kRecoveryEmail) ?? '';

    File? file;
    if (path != null && path.isNotEmpty) {
      final candidate = File(path);
      if (candidate.existsSync()) {
        file = candidate;
      }
    }

    if (!mounted) return;
    setState(() {
      _avatarFile = file;
      _email = email;
      _loading = false;
    });
  }

  Future<void> _pickAvatar() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (picked == null) return;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kAvatarPath, picked.path);

    if (!mounted) return;
    setState(() => _avatarFile = File(picked.path));
    widget.onProfileUpdated?.call();
  }

  Future<void> _editRecoveryEmailDialog() async {
    final ctrl = TextEditingController(text: _email);

    await showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('بريد استرجاع البيانات (Gmail)'),
          content: TextField(
            controller: ctrl,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              hintText: 'example@gmail.com',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () async {
                final value = ctrl.text.trim();
                final prefs = await SharedPreferences.getInstance();
                await prefs.setString(_kRecoveryEmail, value);
                if (!mounted) return;
                setState(() => _email = value);
                widget.onProfileUpdated?.call();
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );

    ctrl.dispose();
  }

  Future<void> _sendBackupToEmail() async {
    final targetEmail = _email.trim();
    if (targetEmail.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('احفظ بريد Gmail أولاً لاسترجاع البيانات')),
      );
      return;
    }

    final jsonBackup = widget.backupJsonProvider?.call();
    if (jsonBackup == null || jsonBackup.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لا توجد بيانات نسخة احتياطية متاحة حالياً')),
      );
      return;
    }

    await Share.share(
      jsonBackup,
      subject: 'نسخة احتياطية FaceQuran ($targetEmail)',
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const SizedBox(
        height: 88,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Card(
        margin: const EdgeInsets.all(12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              GestureDetector(
                onTap: _pickAvatar,
                child: Stack(
                  children: [
                    CircleAvatar(
                      radius: 32,
                      backgroundColor: const Color(0xFF1877F2).withValues(alpha: 0.12),
                      backgroundImage:
                          _avatarFile != null ? FileImage(_avatarFile!) : null,
                      child: _avatarFile == null
                          ? const Icon(
                              Icons.person,
                              size: 34,
                              color: Color(0xFF1877F2),
                            )
                          : null,
                    ),
                    Positioned(
                      bottom: 0,
                      left: 0,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          color: Color(0xFF1877F2),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.camera_alt,
                          size: 14,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'FaceQuran',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _email.isEmpty
                          ? 'لم يتم تحديد بريد Gmail للاسترجاع'
                          : 'الاسترجاع: $_email',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: _email.isEmpty ? Colors.black54 : Colors.green[700],
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'تعديل بريد الاسترجاع',
                icon: const Icon(Icons.email_outlined),
                onPressed: _editRecoveryEmailDialog,
              ),
              if (widget.backupJsonProvider != null)
                IconButton(
                  tooltip: 'إرسال نسخة احتياطية',
                  icon: const Icon(Icons.cloud_upload_outlined),
                  onPressed: _sendBackupToEmail,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
