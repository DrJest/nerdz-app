import 'package:material_ui/material_ui.dart';
import 'package:nerdz/config.dart';
import 'package:nerdz/nav.dart';
import 'package:nerdz/state/app_state.dart';
import 'package:nerdz/theme.dart';
import 'package:nerdz/widgets/logo.dart';
import 'package:provider/provider.dart';

class LoginPage extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: NerdzLogo(
                      style: theme.textTheme.displayMedium?.copyWith(fontWeight: FontWeight.w900, letterSpacing: 2),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Share your code, talk about nerd stuff, follow people and projects.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.nc.muted),
                  ),
                  const SizedBox(height: 40),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
                    onPressed: app.busy ? null : app.login,
                    icon: app.busy
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.login),
                    label: const Text('Log in with NERDZ'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => openUrl(context, '${Config.siteUrl}/register.php'),
                    child: const Text('Create an account'),
                  ),
                  if (app.error != null) ...[
                    const SizedBox(height: 20),
                    Text(
                      app.error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ],
                  const SizedBox(height: 32),
                  Text(
                    'You log in on the NERDZ website and authorize this app: your password is never given to the app.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.nc.muted, fontSize: 12.5),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
