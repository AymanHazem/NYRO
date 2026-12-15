import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/nyro_theme.dart';
import '../../../../core/theme/nyro_tokens.dart';

class SettingsSectionHeader extends StatelessWidget {
  const SettingsSectionHeader({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        start: NyroSpacing.xxs,
        bottom: NyroSpacing.xs,
      ),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall
            ?.copyWith(color: tokens.accentSoft),
      ),
    );
  }
}

class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    return Material(
      color: tokens.deck,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusLg),
        side: BorderSide(color: tokens.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Divider(indent: 68, color: tokens.hairlineFaint),
            children[i],
          ],
        ],
      ),
    );
  }
}

class SettingsTile extends StatelessWidget {
  const SettingsTile({
    super.key,
    required this.leading,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.onTap,
    this.endPadding = NyroSpacing.md,
    this.verticalPadding = NyroSpacing.xxs,
    this.tabularSubtitle = false,
  });

  final Widget leading;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final double endPadding;
  final double verticalPadding;
  final bool tabularSubtitle;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsetsDirectional.fromSTEB(
        NyroSpacing.md,
        verticalPadding,
        endPadding,
        verticalPadding,
      ),
      leading: leading,
      title: Text(title),
      subtitle: Text(
        subtitle,
        style: tabularSubtitle ? NyroTheme.tabularStyle : null,
      ),
      trailing: trailing,
      onTap: onTap,
    );
  }
}

class SettingsIconBadge extends StatelessWidget {
  const SettingsIconBadge({
    super.key,
    required this.tintColor,
    required this.child,
  });

  factory SettingsIconBadge.icon({
    required IconData icon,
    required Color iconColor,
    required Color tintColor,
  }) {
    return SettingsIconBadge(
      tintColor: tintColor,
      child: Icon(icon, size: 19, color: iconColor),
    );
  }

  final Color tintColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: tintColor,
        borderRadius: BorderRadius.circular(NyroRadius.sm),
      ),
      child: Center(child: child),
    );
  }
}

class CreatorLink {
  const CreatorLink({
    required this.label,
    required this.semanticLabel,
    required this.url,
    required this.copyValue,
    required this.icon,
  });

  final String label;
  final String semanticLabel;
  final String url;
  final String copyValue;
  final IconData icon;
}

const _creatorEmail = 'ayman.hazem.gassar@gmail.com';

const _creatorLinks = <CreatorLink>[
  CreatorLink(
    label: 'Email',
    semanticLabel: 'Email Ayman Hazem',
    url: 'mailto:$_creatorEmail',
    copyValue: _creatorEmail,
    icon: Icons.mail_outline_rounded,
  ),
  CreatorLink(
    label: 'GitHub',
    semanticLabel: 'Open GitHub profile',
    url: 'https://github.com/AymanHazem',
    copyValue: 'https://github.com/AymanHazem',
    icon: Icons.code_rounded,
  ),
  CreatorLink(
    label: 'LinkedIn',
    semanticLabel: 'Open LinkedIn profile',
    url: 'https://www.linkedin.com/in/ayman-hazem/',
    copyValue: 'https://www.linkedin.com/in/ayman-hazem/',
    icon: Icons.work_outline_rounded,
  ),
  CreatorLink(
    label: 'Portfolio',
    semanticLabel: 'Open portfolio website',
    url: 'https://aymanhazem.vercel.app/',
    copyValue: 'https://aymanhazem.vercel.app/',
    icon: Icons.language_rounded,
  ),
];

class CreatorCard extends StatelessWidget {
  const CreatorCard({
    super.key,
    required this.onOpenLink,
    required this.onCopyLink,
  });

  final ValueChanged<CreatorLink> onOpenLink;
  final ValueChanged<CreatorLink> onCopyLink;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final theme = Theme.of(context);
    final linkStyle = OutlinedButton.styleFrom(
      backgroundColor: tokens.deckElevated,
      foregroundColor: tokens.inkPrimary,
      iconColor: tokens.accentSoft,
      minimumSize: const Size(0, NyroLayout.compactTouchTarget),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.symmetric(
        horizontal: NyroSpacing.sm,
        vertical: NyroSpacing.xs,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(NyroRadius.pill),
      ),
      textStyle: theme.textTheme.labelMedium?.copyWith(
        fontWeight: FontWeight.w600,
      ),
    );

    return SettingsGroup(
      children: [
        Padding(
          padding: const EdgeInsets.all(NyroSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SettingsIconBadge(
                    tintColor: tokens.accentTint,
                    child: ExcludeSemantics(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'AH',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontFamily: NyroTheme.displayFontFamily,
                              fontWeight: FontWeight.w700,
                              color: tokens.accentSoft,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: NyroSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Ayman Hazem',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: tokens.inkPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _creatorEmail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: tokens.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: NyroSpacing.sm),
              Wrap(
                spacing: NyroSpacing.xs,
                runSpacing: NyroSpacing.xs,
                children: [
                  for (final link in _creatorLinks)
                    Tooltip(
                      message: link.semanticLabel,
                      child: OutlinedButton.icon(
                        style: linkStyle,
                        onPressed: () => onOpenLink(link),
                        onLongPress: () => onCopyLink(link),
                        icon: Icon(link.icon, size: 16),
                        label: Text(link.label),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
