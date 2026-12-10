#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "$0")" && pwd -P)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd -P)"
source "$SCRIPT_DIR/host-tools-env.sh"

LOCK_FILE="$PROJECT_ROOT/toolchain/openssl-3.5.10.lock"
PATCH_FILE="$PROJECT_ROOT/toolchain/patches/openssl/0001-orbis-use-sdk-ipv6-address-layout.patch"
SDK_ROOT="$(printenv ORBIS_SDK_BUNDLE 2>/dev/null || true)"
DEPS_PREFIX="$(printenv ORBIS_DEPS_PREFIX 2>/dev/null || printf '%s' "$PROJECT_ROOT/build/deps-orbis")"
TEMP_SOURCE=""

lock_value() {
  awk -F= -v key="$1" '$1 == key { count++; value=substr($0, index($0, "=") + 1) } END { if (count != 1 || value == "") exit 1; print value }' "$LOCK_FILE"
}

for key in version archive url sha512 sha256 source_date_epoch; do
  lock_value "$key" >/dev/null || { echo "Verrou OpenSSL invalide : $key" >&2; exit 1; }
done

VERSION="$(lock_value version)"
ARCHIVE="$(lock_value archive)"
URL="$(lock_value url)"
SHA512="$(lock_value sha512)"
SHA256="$(lock_value sha256)"
SOURCE_DATE_EPOCH="$(lock_value source_date_epoch)"

[[ "$VERSION" == "3.5.10" ]] || { echo "Version OpenSSL inattendue : $VERSION" >&2; exit 1; }
[[ "$ARCHIVE" == "openssl-$VERSION.tar.gz" ]] || { echo "Nom d'archive OpenSSL inattendu." >&2; exit 1; }
[[ "$URL" == "https://www.openssl.org/source/$ARCHIVE" ]] || { echo "URL OpenSSL non officielle ou inattendue." >&2; exit 1; }
[[ "$SHA512" =~ ^[[:xdigit:]]{128}$ ]] || { echo "SHA-512 OpenSSL invalide." >&2; exit 1; }
[[ "$SHA256" =~ ^[[:xdigit:]]{64}$ ]] || { echo "SHA-256 OpenSSL invalide." >&2; exit 1; }
[[ "$SOURCE_DATE_EPOCH" =~ ^[0-9]+$ ]] || { echo "SOURCE_DATE_EPOCH OpenSSL invalide." >&2; exit 1; }
[[ -s "$PATCH_FILE" ]] || { echo "Patch Orbis OpenSSL absent." >&2; exit 1; }
PATCH_SHA256="$(sha256sum "$PATCH_FILE" | awk '{print $1}')"

[[ -n "$SDK_ROOT" ]] || { echo "ORBIS_SDK_BUNDLE est obligatoire." >&2; exit 2; }
SDK_ROOT="$(realpath -e "$SDK_ROOT")"
for required_path in \
  "$SDK_ROOT/toolchain/orbis-sdk.cmake" \
  "$SDK_ROOT/sdk/include/netinet/in.h" \
  "$SDK_ROOT/sdk/lib/crt1.o" \
  "$SDK_ROOT/orbis-compat/cmake/orbis-tls.ld" \
  "$SDK_ROOT/orbis-compat/build/liborbis-compat.a"; do
  [[ -e "$required_path" ]] || { echo "Composant SDK absent : $required_path" >&2; exit 1; }
done

for tool in curl sha512sum sha256sum tar patch perl make cmake ninja clang llvm-ar llvm-ranlib llvm-nm readelf pkg-config date; do
  command -v "$tool" >/dev/null || { echo "Outil absent : $tool" >&2; exit 2; }
done

DEPS_PREFIX="$(mkdir -p "$DEPS_PREFIX" && realpath -e "$DEPS_PREFIX")"
[[ "$DEPS_PREFIX" != "$SDK_ROOT" && "$DEPS_PREFIX" != "$SDK_ROOT/"* ]] || {
  echo "Le préfixe cible doit rester distinct du SDK." >&2
  exit 1
}
export ORBIS_DEPS_PREFIX="$DEPS_PREFIX"
bash "$PROJECT_ROOT/toolchain/scripts/prepare-orbis-deps.sh"

PKG_CONFIG_WRAPPER="$DEPS_PREFIX/bin/orbis-pkg-config"
[[ -x "$PKG_CONFIG_WRAPPER" ]] || { echo "Lanceur pkg-config Orbis absent." >&2; exit 1; }
unset PKG_CONFIG_PATH PKG_CONFIG_SYSROOT_DIR
export PKG_CONFIG="$PKG_CONFIG_WRAPPER"
export PKG_CONFIG_LIBDIR="$DEPS_PREFIX/lib/pkgconfig"

TARGET="x86_64-pc-freebsd12-elf"
CC="$(command -v clang)"
AR="$(command -v llvm-ar)"
RANLIB="$(command -v llvm-ranlib)"
NM="$(command -v llvm-nm)"
TARGET_FLAGS="--target=$TARGET -fPIC -funwind-tables -O2"
CPPFLAGS="-D__PS4__ -DPS4 -D__ORBIS__ -D_BSD_SOURCE=1 -isysroot $SDK_ROOT/sdk -isystem $SDK_ROOT/orbis-compat/include -isystem $SDK_ROOT/sdk/include -I$DEPS_PREFIX/include"
CONFIGURE_LDFLAGS="-L$DEPS_PREFIX/lib -fuse-ld=lld -nostdlib -pie -Wl,-m,elf_x86_64 -Wl,--script=$SDK_ROOT/orbis-compat/cmake/orbis-tls.ld -Wl,--eh-frame-hdr -Wl,--no-rosegment -L$SDK_ROOT/sdk/lib -Wl,--whole-archive $SDK_ROOT/orbis-compat/build/liborbis-compat.a -Wl,--no-whole-archive -lc -lkernel -lc++ $SDK_ROOT/sdk/lib/crt1.o"
OPENSSL_DATA_DIR="/usr/local/ssl"
OPENSSL_ENGINES_DIR="/usr/local/lib/engines-3"
OPENSSL_MODULES_DIR="/usr/local/lib/ossl-modules"
export SOURCE_DATE_EPOCH LC_ALL=C

SOURCE_CACHE="$PROJECT_ROOT/build/sources"
SOURCE_ARCHIVE="$SOURCE_CACHE/$ARCHIVE"
BUILD_ROOT="$DEPS_PREFIX/work/openssl-$VERSION-$HOST_TOOLCHAIN_ID-$(printf '%s' "$SHA512" | cut -c1-12)-$(printf '%s' "$PATCH_SHA256" | cut -c1-12)-epoch1796135284-target-usr-local-ssl-engines3-modules"
SOURCE_DIR="$BUILD_ROOT/source"
SMOKE_DIR="$BUILD_ROOT/smoke"
LOG_DIR="$DEPS_PREFIX/logs"
mkdir -p "$SOURCE_CACHE" "$BUILD_ROOT" "$LOG_DIR"

if [[ -f "$SOURCE_ARCHIVE" ]]; then
  [[ "$(sha512sum "$SOURCE_ARCHIVE" | awk '{print $1}')" == "$SHA512" ]] || {
    echo "SHA-512 de l'archive OpenSSL en cache incorrect." >&2
    exit 1
  }
  [[ "$(sha256sum "$SOURCE_ARCHIVE" | awk '{print $1}')" == "$SHA256" ]] || {
    echo "SHA-256 de l'archive OpenSSL en cache incorrect." >&2
    exit 1
  }
else
  TEMP_ARCHIVE="$SOURCE_ARCHIVE.part"
  curl --fail --location --retry 2 --connect-timeout 15 --max-time 300 "$URL" --output "$TEMP_ARCHIVE"
  [[ "$(sha512sum "$TEMP_ARCHIVE" | awk '{print $1}')" == "$SHA512" ]] || {
    rm -f "$TEMP_ARCHIVE"
    echo "SHA-512 de l'archive OpenSSL téléchargée incorrect." >&2
    exit 1
  }
  [[ "$(sha256sum "$TEMP_ARCHIVE" | awk '{print $1}')" == "$SHA256" ]] || {
    rm -f "$TEMP_ARCHIVE"
    echo "SHA-256 de l'archive OpenSSL téléchargée incorrect." >&2
    exit 1
  }
  mv "$TEMP_ARCHIVE" "$SOURCE_ARCHIVE"
fi

SOURCE_MARKER="$SOURCE_DIR/.source-inputs.txt"
if [[ -d "$SOURCE_DIR" ]]; then
  [[ -f "$SOURCE_MARKER" ]] || { echo "Sources OpenSSL existantes sans marqueur de provenance." >&2; exit 1; }
  grep -Fxq "archive_sha512=$SHA512" "$SOURCE_MARKER" || { echo "Archive OpenSSL différente des sources extraites." >&2; exit 1; }
  grep -Fxq "archive_sha256=$SHA256" "$SOURCE_MARKER" || { echo "Archive OpenSSL différente des sources extraites." >&2; exit 1; }
  grep -Fxq "patch_sha256=$PATCH_SHA256" "$SOURCE_MARKER" || { echo "Patch OpenSSL différent des sources extraites." >&2; exit 1; }
else
  TEMP_SOURCE="$SOURCE_DIR.part.$$"
  mkdir -p "$TEMP_SOURCE"
  trap 'if [[ -n "$TEMP_SOURCE" && -d "$TEMP_SOURCE" ]]; then rm -rf "$TEMP_SOURCE"; fi' EXIT
  tar -xf "$SOURCE_ARCHIVE" --strip-components=1 -C "$TEMP_SOURCE"
  [[ -f "$TEMP_SOURCE/Configure" && -f "$TEMP_SOURCE/crypto/bio/bss_dgram.c" && -f "$TEMP_SOURCE/include/openssl/ssl.h.in" ]] || {
    echo "Archive OpenSSL incomplète." >&2
    exit 1
  }
  patch --directory="$TEMP_SOURCE" -p1 --forward --batch --input="$PATCH_FILE" 2>&1 | tee "$LOG_DIR/openssl-patch.log"
  printf '%s\n' "archive_sha512=$SHA512" "archive_sha256=$SHA256" "patch_sha256=$PATCH_SHA256" > "$TEMP_SOURCE/.source-inputs.txt"
  mv "$TEMP_SOURCE" "$SOURCE_DIR"
  TEMP_SOURCE=""
  trap - EXIT
fi

grep -Fq '#define s6_addr32 __in6_union.__s6_addr32' "$SOURCE_DIR/crypto/bio/bss_dgram.c" || {
  echo "Le patch IPv6 Orbis OpenSSL n'est pas présent dans les sources." >&2
  exit 1
}

BUILD_INPUTS="archive_sha512=$SHA512
archive_sha256=$SHA256
patch_sha256=$PATCH_SHA256
sdk=$SDK_ROOT
prefix=$DEPS_PREFIX
target=$TARGET
cc=$CC
ar=$AR
ranlib=$RANLIB
clang=$($CC --version | head -1)
perl=$(perl -v | sed -n '2p')
host_toolchain=$HOST_TOOLCHAIN_ID
source_date_epoch=$SOURCE_DATE_EPOCH
openssl_data_dir=$OPENSSL_DATA_DIR
openssl_engines_dir=$OPENSSL_ENGINES_DIR
openssl_modules_dir=$OPENSSL_MODULES_DIR
cflags=$TARGET_FLAGS
cppflags=$CPPFLAGS
configure_ldflags=$CONFIGURE_LDFLAGS
options=BSD-x86_64,no-shared,zlib,no-tests,no-module,no-devcryptoeng,no-async,no-apps,no-docs"
BUILD_INPUTS_FILE="$BUILD_ROOT/build-inputs.txt"
if [[ -f "$BUILD_INPUTS_FILE" ]]; then
  [[ "$(cat "$BUILD_INPUTS_FILE")" == "$BUILD_INPUTS" ]] || {
    echo "Entrées du build OpenSSL différentes ; refus de réutiliser ce répertoire." >&2
    exit 1
  }
else
  printf '%s' "$BUILD_INPUTS" > "$BUILD_INPUTS_FILE"
fi

JOBS="$(printenv JOBS 2>/dev/null || nproc)"
[[ "$JOBS" =~ ^[1-9][0-9]*$ ]] || { echo "JOBS invalide." >&2; exit 2; }

echo "=== Configurer OpenSSL $VERSION pour Orbis (BSD-x86_64) ==="
(
  cd "$SOURCE_DIR"
  env CC="$CC" AR="$AR" RANLIB="$RANLIB" NM="$NM" \
    CFLAGS="$TARGET_FLAGS" CPPFLAGS="$CPPFLAGS" LDFLAGS="$CONFIGURE_LDFLAGS" \
    perl ./Configure BSD-x86_64 no-shared zlib no-tests no-module no-devcryptoeng no-async no-apps no-docs \
      --prefix="$DEPS_PREFIX" --openssldir="$OPENSSL_DATA_DIR" --libdir=lib \
    2>&1 | tee "$LOG_DIR/openssl-configure.log"
  sed -i "s|^ENGINESDIR=.*|ENGINESDIR=$OPENSSL_ENGINES_DIR|" Makefile
  sed -i "s|^MODULESDIR=.*|MODULESDIR=$OPENSSL_MODULES_DIR|" Makefile
  grep -Fxq "ENGINESDIR=$OPENSSL_ENGINES_DIR" Makefile || {
    echo "Le chemin des moteurs OpenSSL n'est pas un chemin Orbis." >&2
    exit 1
  }
  grep -Fxq "MODULESDIR=$OPENSSL_MODULES_DIR" Makefile || {
    echo "Le chemin des modules OpenSSL n'est pas un chemin Orbis." >&2
    exit 1
  }
  grep -Fxq "OPENSSLDIR=$OPENSSL_DATA_DIR" Makefile || {
    echo "Le répertoire de données OpenSSL n'est pas un chemin Orbis." >&2
    exit 1
  }
  if grep -E '^PROGRAMS=.*apps/openssl' Makefile >/dev/null; then
    echo "La configuration no-apps a laissé l'exécutable OpenSSL activé." >&2
    exit 1
  fi
)

echo "=== Compiler les bibliothèques OpenSSL statiques ==="
(
  cd "$SOURCE_DIR"
  make -j"$JOBS" build_libs V=1 LDFLAGS="-L$DEPS_PREFIX/lib" \
    2>&1 | tee "$LOG_DIR/openssl-build.log"
)

for library in libssl.a libcrypto.a; do
  [[ -s "$SOURCE_DIR/$library" ]] || { echo "Archive OpenSSL absente : $library" >&2; exit 1; }
  if llvm-ar t "$SOURCE_DIR/$library" | grep -E 'liborbis-compat|crt1' >/dev/null; then
    echo "$library contient des objets du SDK qui ne doivent pas y être intégrés." >&2
    exit 1
  fi
done

echo "=== Installer uniquement les fichiers de développement OpenSSL ==="
(
  cd "$SOURCE_DIR"
  make install_dev LDFLAGS="-L$DEPS_PREFIX/lib" \
    2>&1 | tee "$LOG_DIR/openssl-install.log"
)

INSTALLED_SSL="$DEPS_PREFIX/lib/libssl.a"
INSTALLED_CRYPTO="$DEPS_PREFIX/lib/libcrypto.a"
for artifact in \
  "$INSTALLED_SSL" "$INSTALLED_CRYPTO" \
  "$DEPS_PREFIX/include/openssl/ssl.h" \
  "$DEPS_PREFIX/include/openssl/opensslv.h" \
  "$DEPS_PREFIX/lib/pkgconfig/libssl.pc" \
  "$DEPS_PREFIX/lib/pkgconfig/libcrypto.pc" \
  "$DEPS_PREFIX/lib/pkgconfig/openssl.pc"; do
  [[ -s "$artifact" ]] || { echo "Artefact OpenSSL absent : $artifact" >&2; exit 1; }
done

[[ "$("$PKG_CONFIG" --modversion libssl)" == "$VERSION" ]] || { echo "Version pkg-config libssl incorrecte." >&2; exit 1; }
[[ "$("$PKG_CONFIG" --modversion libcrypto)" == "$VERSION" ]] || { echo "Version pkg-config libcrypto incorrecte." >&2; exit 1; }
[[ "$(realpath -e "$("$PKG_CONFIG" --variable=prefix libssl)")" == "$DEPS_PREFIX" ]] || {
  echo "Préfixe pkg-config libssl incorrect." >&2
  exit 1
}
STATIC_LIBS="$("$PKG_CONFIG" --static --libs libssl)"
for required_flag in -lssl -lcrypto -lz -pthread; do
  [[ " $STATIC_LIBS " == *" $required_flag "* ]] || {
    echo "Dépendance statique OpenSSL absente de libssl.pc : $required_flag" >&2
    exit 1
  }
done

for symbol in SSL_CTX_new SSL_connect SSL_read SSL_write SSL_shutdown SSL_get_error \
              SSL_CTX_set_default_verify_paths SSL_CTX_load_verify_locations; do
  llvm-nm -g --defined-only "$INSTALLED_SSL" | grep -E "[[:space:]]$symbol$" >/dev/null || {
    echo "Symbole public OpenSSL absent de libssl.a : $symbol" >&2
    exit 1
  }
done
for symbol in OPENSSL_init_crypto EVP_sha256 OSSL_PROVIDER_load EVP_MD_fetch; do
  llvm-nm -g --defined-only "$INSTALLED_CRYPTO" | grep -E "[[:space:]]$symbol$" >/dev/null || {
    echo "Symbole public OpenSSL absent de libcrypto.a : $symbol" >&2
    exit 1
  }
done
if llvm-ar t "$INSTALLED_CRYPTO" | grep 'eng_devcrypto' >/dev/null; then
  echo "Le moteur devcrypto, absent du SDK, est présent dans libcrypto.a." >&2
  exit 1
fi
if llvm-nm -u "$INSTALLED_CRYPTO" | grep -E '[[:space:]](makecontext|setcontext)$' >/dev/null; then
  echo "Le support async POSIX dépend encore de makecontext/setcontext sur Orbis." >&2
  exit 1
fi
if [[ -e "$DEPS_PREFIX/bin/openssl" ]]; then
  echo "L'exécutable OpenSSL hôte ne doit pas être installé dans le préfixe Orbis." >&2
  exit 1
fi
EXPECTED_BUILD_DATE="$(date -u -d "@$SOURCE_DATE_EPOCH" '+%a %b %e %H:%M:%S %Y UTC')"
grep -Fq '#define DATE "built on: '"$EXPECTED_BUILD_DATE"'"' "$SOURCE_DIR/crypto/buildinf.h" || {
  echo "La date intégrée à OpenSSL ne respecte pas SOURCE_DATE_EPOCH." >&2
  exit 1
}
if find "$DEPS_PREFIX/lib" -maxdepth 1 -type f \( -name 'libssl.so*' -o -name 'libcrypto.so*' \) -print -quit | grep -q .; then
  echo "Une bibliothèque partagée OpenSSL a été installée." >&2
  exit 1
fi
if find "$DEPS_PREFIX/lib/ossl-modules" -type f -print -quit 2>/dev/null | grep -q .; then
  echo "Des providers dynamiques ont été installés malgré no-module." >&2
  exit 1
fi

if [[ -f "$SMOKE_DIR/CMakeCache.txt" ]]; then
  grep -Fxq "CMAKE_HOME_DIRECTORY:INTERNAL=$PROJECT_ROOT/toolchain/tests/openssl-orbis-smoke" "$SMOKE_DIR/CMakeCache.txt" &&
    grep -Eq "^CMAKE_TOOLCHAIN_FILE:[^=]+=$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake$" "$SMOKE_DIR/CMakeCache.txt" &&
    grep -Eq "^ORBIS_DEPS_PREFIX:[^=]+=$DEPS_PREFIX$" "$SMOKE_DIR/CMakeCache.txt" || {
      echo "Cache smoke OpenSSL incompatible." >&2
      exit 1
    }
elif [[ -d "$SMOKE_DIR" && -n "$(find "$SMOKE_DIR" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
  echo "Répertoire smoke OpenSSL non vide sans cache CMake." >&2
  exit 1
fi

echo "=== Configurer le smoke CMake/Ninja Orbis ==="
cmake -S "$PROJECT_ROOT/toolchain/tests/openssl-orbis-smoke" -B "$SMOKE_DIR" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
  -DORBIS_SDK_BUNDLE_ROOT="$SDK_ROOT" -DORBIS_DEPS_PREFIX="$DEPS_PREFIX" \
  2>&1 | tee "$LOG_DIR/openssl-smoke-configure.log"
cmake --build "$SMOKE_DIR" --parallel "$JOBS" --verbose \
  2>&1 | tee "$LOG_DIR/openssl-smoke-build.log"

SMOKE_BINARY="$SMOKE_DIR/openssl-orbis-smoke"
readelf -h "$SMOKE_BINARY" | grep -E 'Machine:[[:space:]]+Advanced Micro Devices X86-64' >/dev/null
readelf -d "$SMOKE_BINARY" | grep -F '[libkernel.so]' >/dev/null
readelf -d "$SMOKE_BINARY" | grep -F '[libSceNet.so]' >/dev/null
for symbol in SSL_CTX_new SSL_connect OPENSSL_init_ssl OSSL_PROVIDER_load EVP_MD_fetch; do
  llvm-nm "$SMOKE_BINARY" | grep -E "[[:space:]]T $symbol$" >/dev/null || {
    echo "Symbole OpenSSL absent de l'ELF smoke : $symbol" >&2
    exit 1
  }
done

{
  echo "Version : $VERSION"
  echo "SHA-512 archive : $SHA512"
  echo "SHA-256 archive : $SHA256"
  echo "Patch SHA-256 : $PATCH_SHA256"
  echo "Bibliothèque SSL : $INSTALLED_SSL"
  echo "Taille SSL : $(stat -c %s "$INSTALLED_SSL") octets"
  echo "SHA-256 SSL : $(sha256sum "$INSTALLED_SSL" | awk '{print $1}')"
  echo "Bibliothèque Crypto : $INSTALLED_CRYPTO"
  echo "Taille Crypto : $(stat -c %s "$INSTALLED_CRYPTO") octets"
  echo "SHA-256 Crypto : $(sha256sum "$INSTALLED_CRYPTO" | awk '{print $1}')"
  echo "pkg-config statique : $STATIC_LIBS"
  echo "Cible : $TARGET / BSD-x86_64"
  echo "OpenSSL data dir cible : $OPENSSL_DATA_DIR"
  echo "OpenSSL engines dir cible : $OPENSSL_ENGINES_DIR"
  echo "OpenSSL modules dir cible : $OPENSSL_MODULES_DIR"
  echo "SOURCE_DATE_EPOCH : $SOURCE_DATE_EPOCH"
  echo "Smoke ELF : $SMOKE_BINARY"
  echo "Build : SUCCESS"
  echo "Exécution PS4 : NON TESTÉE"
} | tee "$LOG_DIR/openssl-summary.txt"
