import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';
import 'package:mangayomi/providers/l10n_providers.dart';

/// The inside of a bottom sheet (open it with showShioriSheet) offering to set an image as the cover, share it or save it
/// to the gallery. Used for reader pages and for player screenshots.
///
/// Each action gets the sheet's own context, to pop it or to anchor the
/// share popover to it.
class ImageActionsSheet extends StatelessWidget {
  const ImageActionsSheet({
    super.key,
    required this.onSetCover,
    required this.onShare,
    required this.onSave,
    this.footer,
  });

  final ValueChanged<BuildContext> onSetCover;
  final ValueChanged<BuildContext> onShare;
  final ValueChanged<BuildContext> onSave;

  /// Shown under the actions, for options specific to the image source.
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    // The sheet (showShioriSheet) brings the handle and the surface.
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              ImageSheetActionButton(
                label: context.l10n.set_as_cover,
                icon: Symbols.image_rounded,
                onPressed: () => onSetCover(context),
              ),
              ImageSheetActionButton(
                label: context.l10n.share,
                icon: Symbols.share_rounded,
                onPressed: () => onShare(context),
              ),
              ImageSheetActionButton(
                label: context.l10n.save,
                icon: Symbols.save_rounded,
                onPressed: () => onSave(context),
              ),
            ],
          ),
          ?footer,
        ],
      ),
    );
  }
}

/// One of [ImageActionsSheet]'s actions, also for a [ImageActionsSheet.footer]
/// that offers more in the same style. It runs [onPressed], or opens a menu
/// of [menuItems].
class ImageSheetActionButton extends StatefulWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final List<ShioriMenuItem>? menuItems;

  const ImageSheetActionButton({
    super.key,
    required this.label,
    required this.icon,
    this.onPressed,
    this.menuItems,
  }) : assert((onPressed == null) != (menuItems == null));

  @override
  State<ImageSheetActionButton> createState() => _ImageSheetActionButtonState();
}

class _ImageSheetActionButtonState extends State<ImageSheetActionButton> {
  final _menu = MenuController();

  void _toggleMenu() => _menu.isOpen ? _menu.close() : _menu.open();

  @override
  Widget build(BuildContext context) {
    final menuItems = widget.menuItems;
    final face = Column(
      mainAxisSize: MainAxisSize.min,
      spacing: ShioriSpace.s4,
      children: [
        Icon(widget.icon, color: context.shiori.color.accentInk),
        Text(
          widget.label,
          style: context.shiori.text.meta.copyWith(
            color: context.shiori.color.fg,
          ),
        ),
      ],
    );
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(ShioriSpace.s16),
        child: Material(
          type: MaterialType.transparency,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ShioriShape.card),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onPressed ?? _toggleMenu,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: ShioriSpace.s12),
              // The menu opens at the icon, not at the edge of a button that
              // can be half a window wide.
              child: Center(
                heightFactor: 1,
                child: menuItems == null
                    ? face
                    : MenuAnchor(
                        controller: _menu,
                        style: shioriMenuStyle(context),
                        menuChildren: [
                          for (final item in menuItems) ShioriMenuEntry(item),
                        ],
                        child: face,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
