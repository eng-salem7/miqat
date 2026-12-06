import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/theme/app_theme.dart';

/// Screen displaying App information, Developer profile, and privacy-clean direct contact buttons.
/// Follows strict privacy rule: NO raw phone numbers or usernames are displayed as visible text.
class AboutDeveloperScreen extends StatelessWidget {
  const AboutDeveloperScreen({super.key});

  static const String _whatsappUrl = 'https://wa.me/967780080503';
  static const String _telegramUrl = 'https://t.me/Zn_person';
  static const String _instagramUrl = 'https://instagram.com/nexco.d';

  Future<void> _launchUrl(BuildContext context, String urlString) async {
    final uri = Uri.parse(urlString);
    try {
      final success = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!success && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر فتح الرابط المطلوب على الجهاز')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('حدث خطأ أثناء فتح الرابط: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFDFBF7),
      appBar: AppBar(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('عن المطور'),
        ),
        backgroundColor: const Color(0xFF0B3D2E),
        foregroundColor: const Color(0xFFECE4D1),
        elevation: 0,
        actions: const [ThemeToggleButton()],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. App Header Card
            _buildAppHeaderCard(),

            const SizedBox(height: 20),

            // 2. Developer Profile Card
            _buildDeveloperCard(),

            const SizedBox(height: 24),

            // 3. Direct Contact Buttons Section
            _buildContactSection(context),

            const SizedBox(height: 30),

            // Warm Closing Note
            const Center(
              child: Text(
                'تطبيق ميقات · وقف لله تعالى · مجاني وبدون إعلانات',
                style: TextStyle(
                  fontFamily: 'Amiri',
                  fontSize: 13,
                  color: Color(0xFF8C6D37),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAppHeaderCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE5D4A3)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(8),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          // App Logo
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFFC5A059), width: 2),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0B3D2E).withAlpha(30),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ClipOval(
              child: Image.asset(
                'assets/images/miqat.png',
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  color: const Color(0xFF0B3D2E),
                  child: const Icon(Icons.access_time_filled, color: Color(0xFFC5A059), size: 40),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'تطبيق ميقات',
            style: TextStyle(
              fontFamily: 'Amiri',
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Color(0xFF0B3D2E),
            ),
          ),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xFFC5A059).withAlpha(25),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Text(
              'الإصدار 1.0.0',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Color(0xFF8C6D37),
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'تطبيق إسلامي شامل ومجاني بدون أي إعلانات، صُمم ليكون رفيق المسلم اليومي في تلاوة القرآن الكريم بالتفسير وأحكام التجويد، أدوات الحفظ والمراجعة الذكية، أذكار الصباح والمساء، ومواقيت الصلاة الدقيقة مع الأذان التلقائي.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13.5,
              height: 1.7,
              color: Color(0xFF4A4A4A),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeveloperCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0B3D2E), Color(0xFF144D3B)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0B3D2E).withAlpha(50),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          // Developer Avatar Icon
          Container(
            width: 70,
            height: 70,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withAlpha(20),
              border: Border.all(color: const Color(0xFFC5A059), width: 2),
            ),
            child: const Icon(
              Icons.engineering_rounded,
              color: Color(0xFFF3E5AB),
              size: 38,
            ),
          ),
          const SizedBox(height: 14),
          // Developer Name & Title
          const Text(
            'المهندس سالم الوهاشي',
            style: TextStyle(
              fontFamily: 'Amiri',
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 4),
          // Role / Bio
          const Text(
            'مطور تطبيقات الهواتف الذكية والأنظمة البرمجية',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Color(0xFFC5A059),
            ),
          ),
          const SizedBox(height: 16),
          // Warm Closing Dua Banner
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white.withAlpha(15),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white.withAlpha(30)),
            ),
            child: const Text(
              '«نسأل الله أن يجعل هذا العمل خالصاً لوجهه الكريم وصدقة جارية، لا تنسونا من صالح دعائكم.»',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Amiri',
                fontSize: 15,
                height: 1.6,
                color: Color(0xFFFDFBF7),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContactSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 4,
              height: 18,
              decoration: BoxDecoration(
                color: const Color(0xFFC5A059),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 8),
            const Text(
              'تواصل مع المطور',
              style: TextStyle(
                fontFamily: 'Amiri',
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Color(0xFF0B3D2E),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // 3 Contact Buttons
        // 1. WhatsApp
        _buildContactButton(
          title: 'واتساب',
          subtitle: 'مراسلة مباشرة عبر تطبيق واتساب',
          icon: Icons.chat_bubble_rounded,
          iconColor: const Color(0xFF25D366),
          bgColor: const Color(0xFFE8F5E9),
          borderColor: const Color(0xFFA5D6A7),
          onTap: () => _launchUrl(context, _whatsappUrl),
        ),

        const SizedBox(height: 10),

        // 2. Telegram
        _buildContactButton(
          title: 'تليجرام',
          subtitle: 'مراسلة مباشرة عبر تطبيق تليجرام',
          icon: Icons.send_rounded,
          iconColor: const Color(0xFF0088CC),
          bgColor: const Color(0xFFE1F5FE),
          borderColor: const Color(0xFF81D4FA),
          onTap: () => _launchUrl(context, _telegramUrl),
        ),

        const SizedBox(height: 10),

        // 3. Instagram
        _buildContactButton(
          title: 'إنستقرام',
          subtitle: 'زيارة الحساب الرسمي عبر إنستقرام',
          icon: Icons.camera_alt_rounded,
          iconColor: const Color(0xFFE1306C),
          bgColor: const Color(0xFFFCE4EC),
          borderColor: const Color(0xFFF48FB1),
          onTap: () => _launchUrl(context, _instagramUrl),
        ),
      ],
    );
  }

  Widget _buildContactButton({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color iconColor,
    required Color bgColor,
    required Color borderColor,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: borderColor, width: 1.2),
      ),
      color: Colors.white,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: iconColor, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontFamily: 'Amiri',
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0B3D2E),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Colors.black26),
            ],
          ),
        ),
      ),
    );
  }
}
