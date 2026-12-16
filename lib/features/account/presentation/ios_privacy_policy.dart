import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../l10n/fly_localizations.dart';

class IosPrivacyPolicy extends StatefulWidget {
  const IosPrivacyPolicy({super.key});

  @override
  State<IosPrivacyPolicy> createState() => _IosPrivacyPolicyState();
}

class _IosPrivacyPolicyState extends State<IosPrivacyPolicy> {
  static const _publicUrl = String.fromEnvironment(
    'FLY_IOS_PRIVACY_POLICY_URL',
  );
  late Future<String> _policy = rootBundle.loadString(
    'web/public/fly-ios-privacy.txt',
  );

  @override
  Widget build(BuildContext context) {
    final zh = context.l10n.isZh;
    final url = Uri.tryParse(_publicUrl);
    return Scaffold(
      appBar: AppBar(title: Text(zh ? '隐私政策' : 'Privacy Policy')),
      body: SafeArea(
        child: FutureBuilder<String>(
          future: _policy,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: TextButton(
                  onPressed: () => setState(() {
                    _policy = rootBundle.loadString(
                      'web/public/fly-ios-privacy.txt',
                    );
                  }),
                  child: Text(zh ? '重新加载隐私政策' : 'Reload privacy policy'),
                ),
              );
            }
            final policy = snapshot.data;
            if (policy == null) {
              return const Center(child: CircularProgressIndicator.adaptive());
            }
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (url != null && url.scheme == 'https' && url.host.isNotEmpty)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      icon: const Icon(Icons.open_in_new),
                      label: Text(zh ? '查看在线版本' : 'View online version'),
                      onPressed: () async {
                        final opened = await launchUrl(
                          url,
                          mode: LaunchMode.externalApplication,
                        );
                        if (!opened && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                zh
                                    ? '暂时无法打开在线版本'
                                    : 'Cannot open the online version',
                              ),
                            ),
                          );
                        }
                      },
                    ),
                  ),
                SelectableText(policy),
              ],
            );
          },
        ),
      ),
    );
  }
}
