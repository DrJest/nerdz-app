# Sourced by the scripts in tool/: puts flutter and dart on the PATH when they are not already,
# taking the SDK from $FLUTTER_ROOT or from flutter.sdk in android/local.properties, which
# Flutter writes on the first build.
if ! command -v flutter >/dev/null; then
  sdk="${FLUTTER_ROOT:-$(sed -n 's/^flutter\.sdk=//p' android/local.properties 2>/dev/null)}"
  if [[ -n $sdk && -x $sdk/bin/flutter ]]; then
    PATH="$sdk/bin:$PATH"
  else
    echo "error: flutter is not on the PATH; set FLUTTER_ROOT to the Flutter SDK" >&2
    exit 1
  fi
fi
