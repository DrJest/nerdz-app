import 'package:material_ui/material_ui.dart';

/// The name of the site with its dot, like on the website.
class NerdzLogo extends StatelessWidget {
  const new({super.key, this.style});
  final TextStyle? style;

  static const _dot = Color(0xff6ea2ff);

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style.merge(this.style);
    final size = (style.fontSize ?? 14) * .28;
    return Text.rich(
      TextSpan(
        text: 'NERDZ',
        children: [
          // a box has no baseline: it stands on the one of the text
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: Container(
              width: size,
              height: size,
              margin: EdgeInsets.only(left: size * .4),
              decoration: const BoxDecoration(color: _dot, shape: BoxShape.circle),
            ),
          ),
        ],
      ),
      style: style,
      semanticsLabel: 'NERDZ',
    );
  }
}
