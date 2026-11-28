// Development-only entry point; deliberately absent from production navigation.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:fly/l10n/fly_localizations.dart';
import 'package:fly/shared/design_system/app_theme.dart';
import 'package:fly/shared/design_system/priority.dart';
import 'package:fly/shared/design_system/workspace_components.dart';
import 'package:fly/shared/domain/priority.dart';

void main() => runApp(const FlyDesignGallery());

class FlyDesignGallery extends StatefulWidget {
  const FlyDesignGallery({super.key});
  @override
  State<FlyDesignGallery> createState() => _FlyDesignGalleryState();
}

class _FlyDesignGalleryState extends State<FlyDesignGallery> {
  bool dark = false, reduced = false, compact = false;
  PriorityLevel priority = PriorityLevel.medium;
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: FlyTheme.light(),
    darkTheme: FlyTheme.dark(),
    themeMode: dark ? ThemeMode.dark : ThemeMode.light,
    locale: const Locale('en'),
    supportedLocales: FlyLocalizations.supportedLocales,
    localizationsDelegates: const [
      FlyLocalizationsDelegate(),
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
        child: Scaffold(
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const FlyPageHeader(
                  title: 'Fly Calm Workspace',
                  subtitle: 'Development component gallery · no business data',
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    FilterChip(
                      label: const Text('Dark'),
                      selected: dark,
                      onSelected: (v) => setState(() => dark = v),
                    ),
                    FilterChip(
                      label: const Text('Reduce motion'),
                      selected: reduced,
                      onSelected: (v) => setState(() => reduced = v),
                    ),
                    FilterChip(
                      label: const Text('Compact'),
                      selected: compact,
                      onSelected: (v) => setState(() => compact = v),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    FilledButton(
                      onPressed: () {},
                      child: const Text('Primary'),
                    ),
                    OutlinedButton(
                      onPressed: () {},
                      child: const Text('Secondary'),
                    ),
                    const FilledButton(
                      onPressed: null,
                      child: Text('Disabled'),
                    ),
                    const FilledButton(
                      onPressed: null,
                      child: SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Keyboard accessible action',
                      onPressed: () {},
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const TextField(
                  decoration: InputDecoration(
                    labelText: 'Normal input',
                    hintText: 'Focus with Tab',
                  ),
                ),
                const SizedBox(height: 16),
                const TextField(
                  decoration: InputDecoration(
                    labelText: 'Validation',
                    errorText: 'Explain how to fix the field',
                  ),
                ),
                const SizedBox(height: 16),
                PrioritySelector(
                  value: priority,
                  compact: compact,
                  onChanged: (v) => setState(() => priority = v),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final tone in FlyStatusTone.values)
                      FlyStatusChip(
                        label: tone.name,
                        tone: tone,
                        icon: Icons.info_outline,
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                const FlyMoneyText('USD 12,345.67'),
                FlyErrorState(
                  message: 'Connection unavailable',
                  onRetry: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
