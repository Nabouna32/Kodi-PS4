#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="$(cd -- "${SCRIPT_DIR}/../.." && pwd -P)"
SDK_ROOT="${ORBIS_SDK_BUNDLE:-}"
DEPS_PREFIX="${ORBIS_DEPS_PREFIX:-${PROJECT_ROOT}/build/deps-orbis}"

if [[ -z "$SDK_ROOT" ]]; then
  printf 'Erreur : définissez ORBIS_SDK_BUNDLE vers la racine du bundle vérifié.\n' >&2
  exit 2
fi
SDK_ROOT="$(realpath -e -- "$SDK_ROOT")"
mkdir -p "$DEPS_PREFIX"
DEPS_PREFIX="$(realpath -e -- "$DEPS_PREFIX")"

if [[ "$DEPS_PREFIX" == "$SDK_ROOT" || "$DEPS_PREFIX" == "$SDK_ROOT/"* ]]; then
  printf 'Erreur : le préfixe cible ne doit jamais être créé dans le bundle OrbisSDK : %s\n' "$DEPS_PREFIX" >&2
  exit 1
fi

SDK_TOOLCHAIN="$SDK_ROOT/toolchain/orbis-sdk.cmake"
MESON_TEMPLATE="$SDK_ROOT/toolchain/orbis.ini.in"
COMPAT_ROOT="$SDK_ROOT/orbis-compat"
LINKER_SCRIPT="$COMPAT_ROOT/cmake/orbis-tls.ld"
COMPAT_HEADER="$COMPAT_ROOT/include/orbis_prefix.h"
COMPAT_ARCHIVE="$COMPAT_ROOT/build/liborbis-compat.a"

for required in "$SDK_TOOLCHAIN" "$MESON_TEMPLATE" "$LINKER_SCRIPT" "$COMPAT_HEADER" "$COMPAT_ARCHIVE"; do
  if [[ ! -f "$required" ]]; then
    printf 'Erreur : composant officiel OrbisSDK requis absent : %s\n' "$required" >&2
    exit 1
  fi
done

printf 'Modèle Meson officiel : %s\n' "$MESON_TEMPLATE"
grep -nE '@ORBIS_|__BUNDLE__|pkg_config_libdir|pkg-config|cmake =|orbis-tls\.ld' "$MESON_TEMPLATE"

for tool in python3 clang clang++ llvm-ar llvm-strip pkg-config sha256sum; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    printf 'Erreur : outil hôte requis introuvable : %s\n' "$tool" >&2
    exit 2
  fi
done

mkdir -p "$DEPS_PREFIX/bin" "$DEPS_PREFIX/lib/pkgconfig" "$DEPS_PREFIX/libdata/pkgconfig" "$DEPS_PREFIX/meson"
MESON_CROSS_FILE="$DEPS_PREFIX/meson/orbis.ini"
PKG_CONFIG_WRAPPER="$DEPS_PREFIX/bin/orbis-pkg-config"
ORBIS_CC="$(command -v clang)"
ORBIS_CXX="$(command -v clang++)"
ORBIS_AR="$(command -v llvm-ar)"
ORBIS_STRIP="$(command -v llvm-strip)"
PKG_CONFIG_HOST="$(command -v pkg-config)"

python3 - "$MESON_TEMPLATE" "$MESON_CROSS_FILE" "$ORBIS_CC" "$ORBIS_CXX" "$ORBIS_AR" "$ORBIS_STRIP" "$SDK_ROOT" "$DEPS_PREFIX" "$PKG_CONFIG_WRAPPER" <<'PY'
from pathlib import Path
import re
import sys

(
    template_path,
    output_path,
    cc,
    cxx,
    ar,
    strip,
    bundle_root,
    deps_prefix,
    pkg_config_wrapper,
) = sys.argv[1:]

values = {
    "@ORBIS_CC@": cc,
    "@ORBIS_CXX@": cxx,
    "@ORBIS_AR@": ar,
    "@ORBIS_STRIP@": strip,
}

for value in (*values.values(), bundle_root, deps_prefix, pkg_config_wrapper):
    if any(character in value for character in ("'", "\n", "\r")):
        raise SystemExit("Erreur : chemin non représentable dans le cross-file Meson officiel.")

content = Path(template_path).read_text(encoding="utf-8")
for token, value in values.items():
    if token not in content:
        raise SystemExit(f"Erreur : le modèle Meson officiel ne contient pas le marqueur attendu {token}.")
    content = content.replace(token, value)

if "__BUNDLE__" not in content:
    raise SystemExit("Erreur : le modèle Meson officiel ne contient pas le marqueur de racine __BUNDLE__.")
content = content.replace("__BUNDLE__", bundle_root)

pkg_config_entry = "pkg-config = 'pkg-config'"
if content.count(pkg_config_entry) != 1:
    raise SystemExit("Erreur : entrée pkg-config absente ou ambiguë dans le modèle Meson officiel.")
content = content.replace(pkg_config_entry, f"pkg-config = '{pkg_config_wrapper}'")

pkg_config_pattern = re.compile(r"(?m)^(\s*pkg_config_libdir\s*=\s*)'[^']*'(\s*(?:#.*)?)$")
matches = list(pkg_config_pattern.finditer(content))
if len(matches) != 1:
    raise SystemExit("Erreur : propriété pkg_config_libdir absente ou ambiguë dans le modèle Meson officiel.")
content = pkg_config_pattern.sub(
    lambda match: f"{match.group(1)}['{deps_prefix}/lib/pkgconfig', '{deps_prefix}/libdata/pkgconfig']{match.group(2)}",
    content,
    count=1,
)

if "cmake = 'false'" not in content:
    raise SystemExit("Erreur : le modèle Meson ne bloque pas les recherches CMake hôtes.")
if f"pkg_config_libdir = ['{deps_prefix}/lib/pkgconfig', '{deps_prefix}/libdata/pkgconfig']" not in content:
    raise SystemExit("Erreur : le cross-file Meson ne limite pas pkg-config au préfixe Orbis.")
if "__BUNDLE__" in content or "@" in content:
    raise SystemExit("Erreur : marqueur non résolu dans le cross-file Meson généré.")

Path(output_path).write_text(content, encoding="utf-8")
PY

cat > "$PKG_CONFIG_WRAPPER" <<EOF
#!/usr/bin/env bash
set -Eeuo pipefail
unset PKG_CONFIG_PATH PKG_CONFIG_SYSROOT_DIR
export PKG_CONFIG_LIBDIR="$DEPS_PREFIX/lib/pkgconfig:$DEPS_PREFIX/libdata/pkgconfig"
exec "$PKG_CONFIG_HOST" "\$@"
EOF
chmod 755 "$PKG_CONFIG_WRAPPER"

export ORBIS_DEPS_PREFIX="$DEPS_PREFIX"
export PKG_CONFIG_LIBDIR="$DEPS_PREFIX/lib/pkgconfig:$DEPS_PREFIX/libdata/pkgconfig"
unset PKG_CONFIG_PATH PKG_CONFIG_SYSROOT_DIR

printf 'Préfixe Orbis : %s\n' "$DEPS_PREFIX"
printf 'Cross-file Meson officiel : %s\n' "$MESON_CROSS_FILE"
printf 'Modèle Meson : %s\n' "$MESON_TEMPLATE"
printf 'Modèle SHA-256 : %s\n' "$(sha256sum "$MESON_TEMPLATE" | awk '{print $1}')"
printf 'pkg-config cible : %s\n' "$PKG_CONFIG_WRAPPER"
printf 'pkg-config hôte : %s\n' "$PKG_CONFIG_HOST"
printf 'PKG_CONFIG_LIBDIR : %s\n' "$PKG_CONFIG_LIBDIR"
