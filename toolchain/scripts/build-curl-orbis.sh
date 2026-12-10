#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "$0")" && pwd -P)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd -P)"
source "$SCRIPT_DIR/host-tools-env.sh"
LOCK="$PROJECT_ROOT/toolchain/curl-8.10.0.lock"
PATCH_DIR="$PROJECT_ROOT/toolchain/patches/curl"
SDK="$(printenv ORBIS_SDK_BUNDLE 2>/dev/null || true)"
PREFIX="$(printenv ORBIS_DEPS_PREFIX 2>/dev/null || printf '%s' "$PROJECT_ROOT/build/deps-orbis")"
lock() { awk -F= -v k="$1" '$1==k {n++;v=substr($0,index($0,"=")+1)} END {if(n!=1||v=="")exit 1;print v}' "$LOCK"; }
for k in version archive url sha512; do lock "$k" >/dev/null || { echo "Verrou Curl invalide: $k" >&2; exit 1; }; done
VERSION="$(lock version)"; ARCHIVE="$(lock archive)"; URL="$(lock url)"; SHA512="$(lock sha512)"
[[ "$VERSION" == 8.10.0 && "$ARCHIVE" == "curl-$VERSION.tar.xz" && "$URL" == "https://curl.se/download/$ARCHIVE" && "$SHA512" =~ ^[[:xdigit:]]{128}$ ]] || { echo "Identité source Curl invalide." >&2; exit 1; }
P1="$PATCH_DIR/0001-orbis-use-ipproto-ip.patch"; P2="$PATCH_DIR/0002-match-kodi-static-pkgconfig.patch"
for f in "$P1" "$P2"; do [[ -s "$f" ]] || { echo "Patch absent: $f" >&2; exit 1; }; done
H1="$(sha256sum "$P1" | cut -d' ' -f1)"; H2="$(sha256sum "$P2" | cut -d' ' -f1)"
[[ -n "$SDK" ]] || { echo "ORBIS_SDK_BUNDLE obligatoire." >&2; exit 2; }
SDK="$(realpath -e "$SDK")"
for f in "$SDK/toolchain/orbis-sdk.cmake" "$SDK/sdk/include/netinet/in.h" "$SDK/sdk/lib/crt1.o" "$SDK/orbis-compat/cmake/orbis-tls.ld" "$SDK/orbis-compat/build/liborbis-compat.a"; do
  [[ -e "$f" ]] || { echo "Composant SDK absent: $f" >&2; exit 1; }
done
for t in curl sha512sum sha256sum tar patch autoreconf make cmake ninja clang llvm-ar llvm-ranlib llvm-nm readelf pkg-config; do command -v "$t" >/dev/null || { echo "Outil absent: $t" >&2; exit 2; }; done
PREFIX="$(mkdir -p "$PREFIX" && realpath -e "$PREFIX")"
[[ "$PREFIX" != "$SDK" && "$PREFIX" != "$SDK/"* ]] || { echo "Préfixe cible dans le SDK." >&2; exit 1; }
export ORBIS_DEPS_PREFIX="$PREFIX"
bash "$PROJECT_ROOT/toolchain/scripts/prepare-orbis-deps.sh"
PKG="$PREFIX/bin/orbis-pkg-config"; [[ -x "$PKG" ]] || { echo "Lanceur pkg-config absent." >&2; exit 1; }
unset PKG_CONFIG_PATH PKG_CONFIG_SYSROOT_DIR
export PKG_CONFIG="$PKG" PKG_CONFIG_LIBDIR="$PREFIX/lib/pkgconfig"
for spec in libssl:3.5.10 libcrypto:3.5.10 openssl:3.5.10 libnghttp2:1.46.0 zlib:1.3; do
  package="${spec%%:*}"; expected="${spec#*:}"; actual="$("$PKG" --modversion "$package")"
  [[ "$actual" == "$expected" ]] || { echo "Version de dépendance cible incorrecte: $package=$actual (attendu $expected)" >&2; exit 1; }
done
TARGET=x86_64-pc-freebsd12-elf; HOST=x86_64-pc-freebsd12.0
CC="$(command -v clang)"; AR="$(command -v llvm-ar)"; RANLIB="$(command -v llvm-ranlib)"; NM="$(command -v llvm-nm)"
CFLAGS="--target=$TARGET -fPIC -funwind-tables -O2"
CPPFLAGS="-D__PS4__ -DPS4 -D__ORBIS__ -D_BSD_SOURCE=1 -isysroot $SDK/sdk -isystem $SDK/orbis-compat/include -isystem $SDK/sdk/include -I$PREFIX/include"
LDFLAGS="-L$PREFIX/lib -L$SDK/sdk/lib -L$SDK/orbis-compat/build -fuse-ld=lld -nostdlib -pie -Wl,-e,main -Wl,-m,elf_x86_64 -Wl,--script=$SDK/orbis-compat/cmake/orbis-tls.ld -Wl,--eh-frame-hdr -Wl,--no-rosegment"
LIBS="-lorbis-compat -lSceNet -lc -lkernel -lc++ -pthread"
ARCHIVE_PATH="$PROJECT_ROOT/build/sources/$ARCHIVE"; BUILD="$PREFIX/work/curl-$VERSION-$HOST_TOOLCHAIN_ID-$(printf '%s' "$SHA512" | cut -c1-12)-$(printf '%s%s' "$H1" "$H2" | sha256sum | cut -c1-16)-static-ssl-h2-zlib"
SRC="$BUILD/source"; SMOKE="$BUILD/smoke"; LOG="$PREFIX/logs"
mkdir -p "$PROJECT_ROOT/build/sources" "$BUILD" "$LOG"
if [[ -f "$ARCHIVE_PATH" ]]; then
  [[ "$(sha512sum "$ARCHIVE_PATH" | cut -d' ' -f1)" == "$SHA512" ]] || { echo "SHA-512 archive cache incorrect." >&2; exit 1; }
else
  curl --fail --location --retry 2 --connect-timeout 15 --max-time 300 "$URL" -o "$ARCHIVE_PATH.part"
  [[ "$(sha512sum "$ARCHIVE_PATH.part" | cut -d' ' -f1)" == "$SHA512" ]] || { rm -f "$ARCHIVE_PATH.part"; echo "SHA-512 archive téléchargée incorrect." >&2; exit 1; }
  mv "$ARCHIVE_PATH.part" "$ARCHIVE_PATH"
fi
if [[ -d "$SRC" ]]; then
  [[ -f "$SRC/.source-inputs.txt" ]] || { echo "Sources Curl sans provenance." >&2; exit 1; }
  grep -Fxq "archive_sha512=$SHA512" "$SRC/.source-inputs.txt"
  grep -Fxq "patch_socket_sha256=$H1" "$SRC/.source-inputs.txt"
  grep -Fxq "patch_pkgconfig_sha256=$H2" "$SRC/.source-inputs.txt"
else
  TMP="$SRC.part.$$"; mkdir -p "$TMP"; trap 'rm -rf "$TMP"' EXIT
  tar -xf "$ARCHIVE_PATH" --strip-components=1 -C "$TMP"
  [[ -f "$TMP/configure.ac" && -f "$TMP/lib/cf-socket.c" && -f "$TMP/libcurl.pc.in" ]] || { echo "Archive Curl incomplète." >&2; exit 1; }
  patch -d "$TMP" -p1 --forward --batch -i "$P1" 2>&1 | tee "$LOG/curl-socket-patch.log"
  patch -d "$TMP" -p1 --forward --batch -i "$P2" 2>&1 | tee "$LOG/curl-pkgconfig-patch.log"
  grep -Fq 'setsockopt(sockfd, IPPROTO_IP, IP_BIND_ADDRESS_NO_PORT' "$TMP/lib/cf-socket.c"
  ! grep -Fq 'setsockopt(sockfd, SOL_IP, IP_BIND_ADDRESS_NO_PORT' "$TMP/lib/cf-socket.c"
  ! grep -Fq 'Requires: @LIBCURL_PC_REQUIRES@' "$TMP/libcurl.pc.in"
  printf '%s\n' "archive_sha512=$SHA512" "patch_socket_sha256=$H1" "patch_pkgconfig_sha256=$H2" > "$TMP/.source-inputs.txt"
  mv "$TMP" "$SRC"; trap - EXIT
fi
INPUTS="archive=$SHA512
patch_socket=$H1
patch_pkgconfig=$H2
sdk=$SDK
prefix=$PREFIX
target=$TARGET
host=$HOST
cc=$CC
ar=$AR
ranlib=$RANLIB
toolchain=$HOST_TOOLCHAIN_ID
cflags=$CFLAGS
cppflags=$CPPFLAGS
ldflags=$LDFLAGS
libs=$LIBS
configure_options=static,openssl,nghttp2,zlib,ipv6,ca-fallback,no-ldap,no-ssh,no-rtmp,no-idn2,no-psl,no-zstd,no-brotli,no-gssapi,no-http3,no-alternative-tls"
if [[ -f "$BUILD/build-inputs.txt" ]]; then [[ "$(cat "$BUILD/build-inputs.txt")" == "$INPUTS" ]] || { echo "Entrées Curl différentes; cache refusé." >&2; exit 1; }
else printf '%s' "$INPUTS" > "$BUILD/build-inputs.txt"; fi
JOBS="$(printenv JOBS 2>/dev/null || nproc)"
echo "=== Autoreconf Curl $VERSION ==="
(cd "$SRC" && autoreconf -vif 2>&1 | tee "$LOG/curl-autoreconf.log")
echo "=== Configure Curl pour Orbis ==="
(
 cd "$SRC"
 env CC="$CC" AR="$AR" RANLIB="$RANLIB" NM="$NM" CFLAGS="$CFLAGS" CPPFLAGS="$CPPFLAGS" LDFLAGS="$LDFLAGS" LIBS="$LIBS" \
   PKG_CONFIG="$PKG" PKG_CONFIG_LIBDIR="$PKG_CONFIG_LIBDIR" \
   ./configure --build="$(./config.guess)" --host="$HOST" --prefix="$PREFIX" \
   --disable-shared --enable-static --disable-ldap --without-libssh2 \
   --enable-ipv6 --without-librtmp --without-libidn2 --with-ca-fallback \
   --with-ssl="$PREFIX" --with-nghttp2="$PREFIX" --with-zlib="$PREFIX" \
   --without-libpsl --without-zstd --without-brotli --without-gssapi \
   --without-hyper --without-ngtcp2 --without-nghttp3 --without-quiche --without-msh3 \
   --without-gnutls --without-mbedtls --without-wolfssl \
   2>&1 | tee "$LOG/curl-configure.log"
)
grep -Eq '^[[:space:]]*SSL:[[:space:]]+enabled \(OpenSSL v3\+\)' "$LOG/curl-configure.log" || { echo "OpenSSL 3 non activé dans Curl." >&2; exit 1; }
grep -Eq '^[[:space:]]*HTTP2:[[:space:]]+enabled \(nghttp2\)' "$LOG/curl-configure.log" || { echo "HTTP/2 nghttp2 non activé dans Curl." >&2; exit 1; }
grep -Eq '^[[:space:]]*zlib:[[:space:]]+enabled' "$LOG/curl-configure.log" || { echo "zlib non activé dans Curl." >&2; exit 1; }
grep -Eq '^[[:space:]]*IPv6:[[:space:]]+enabled' "$LOG/curl-configure.log" || { echo "IPv6 non activé dans Curl." >&2; exit 1; }
grep -Fq 'Build libcurl:    Shared=no, Static=yes' "$LOG/curl-configure.log" || { echo "Curl n'est pas configuré en statique uniquement." >&2; exit 1; }
echo "=== Build libcurl statique ==="
make -C "$SRC/lib" --jobs="$JOBS" V=1 2>&1 | tee "$LOG/curl-build.log"
BUILT="$SRC/lib/.libs/libcurl.a"; [[ -s "$BUILT" ]] || { echo "libcurl.a absente." >&2; exit 1; }
! llvm-ar t "$BUILT" | grep -E 'liborbis-compat|crt1\.o' >/dev/null || { echo "Objets SDK incorporés à libcurl.a." >&2; exit 1; }
echo "=== Installation ciblée ==="
make -C "$SRC/lib" install 2>&1 | tee "$LOG/curl-install-library.log"
make -C "$SRC/include" install 2>&1 | tee "$LOG/curl-install-headers.log"
make -C "$SRC" install-pkgconfigDATA 2>&1 | tee "$LOG/curl-install-pkgconfig.log"
LIB="$PREFIX/lib/libcurl.a"; PC="$PREFIX/lib/pkgconfig/libcurl.pc"
for f in "$LIB" "$PREFIX/include/curl/curl.h" "$PREFIX/include/curl/curlver.h" "$PREFIX/include/curl/curlbuild.h" "$PC"; do [[ -s "$f" ]] || { echo "Artefact Curl absent: $f" >&2; exit 1; }; done
[[ ! -e "$PREFIX/lib/libcurl.so" ]] || { echo "libcurl partagée installée." >&2; exit 1; }
[[ "$("$PKG" --modversion libcurl)" == "$VERSION" && "$(realpath -e "$("$PKG" --variable=prefix libcurl)")" == "$PREFIX" ]] || { echo "Métadonnées pkg-config Curl incorrectes." >&2; exit 1; }
! grep -E '^(Requires|Requires\.private):' "$PC" >/dev/null || { echo "libcurl.pc conserve des Requires." >&2; exit 1; }
STATIC_LIBS="$("$PKG" --static --libs libcurl)"
for f in -lcurl -lssl -lcrypto -lnghttp2 -lz; do [[ " $STATIC_LIBS " == *" $f "* ]] || { echo "Dépendance statique absente de libcurl.pc: $f" >&2; exit 1; }; done
for s in curl_global_init curl_easy_init curl_easy_setopt curl_version_info; do llvm-nm -g --defined-only "$LIB" | grep -E "[[:space:]]$s$" >/dev/null || { echo "Symbole Curl absent: $s" >&2; exit 1; }; done
llvm-nm -u "$LIB" | grep -E '[[:space:]]nghttp2_session_client_new$' >/dev/null || { echo "Référence nghttp2 absente de libcurl.a." >&2; exit 1; }
if [[ -f "$SMOKE/CMakeCache.txt" ]]; then
 grep -Fxq "CMAKE_HOME_DIRECTORY:INTERNAL=$PROJECT_ROOT/toolchain/tests/curl-orbis-smoke" "$SMOKE/CMakeCache.txt" &&
 grep -Eq "^CMAKE_TOOLCHAIN_FILE:[^=]+=$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake$" "$SMOKE/CMakeCache.txt" &&
 grep -Eq "^ORBIS_DEPS_PREFIX:[^=]+=$PREFIX$" "$SMOKE/CMakeCache.txt" || { echo "Cache smoke Curl incompatible." >&2; exit 1; }
elif [[ -d "$SMOKE" && -n "$(find "$SMOKE" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then echo "Répertoire smoke non vide sans cache." >&2; exit 1; fi
echo "=== Smoke CMake/Ninja Orbis ==="
cmake -S "$PROJECT_ROOT/toolchain/tests/curl-orbis-smoke" -B "$SMOKE" -G Ninja \
 -DCMAKE_TOOLCHAIN_FILE="$PROJECT_ROOT/toolchain/cmake/orbis-sdk-base.cmake" \
 -DORBIS_SDK_BUNDLE_ROOT="$SDK" -DORBIS_DEPS_PREFIX="$PREFIX" 2>&1 | tee "$LOG/curl-smoke-configure.log"
cmake --build "$SMOKE" --parallel "$JOBS" --verbose 2>&1 | tee "$LOG/curl-smoke-build.log"
BIN="$SMOKE/curl-orbis-smoke"
readelf -h "$BIN" | grep -E 'Machine:[[:space:]]+Advanced Micro Devices X86-64' >/dev/null
readelf -d "$BIN" | grep -F '[libkernel.so]' >/dev/null
readelf -d "$BIN" | grep -F '[libSceNet.so]' >/dev/null
for s in curl_global_init curl_easy_setopt curl_version_info SSL_CTX_new nghttp2_hd_deflate_new compress2; do llvm-nm "$BIN" | grep -E "[[:space:]]T $s$" >/dev/null || { echo "Symbole smoke absent: $s" >&2; exit 1; }; done
{
 echo "Version: $VERSION"; echo "SHA-512 archive: $SHA512"; echo "Patch socket SHA-256: $H1"; echo "Patch pkg-config SHA-256: $H2"
 echo "Bibliothèque: $LIB"; echo "Taille: $(stat -c %s "$LIB")"; echo "SHA-256: $(sha256sum "$LIB" | cut -d' ' -f1)"
 echo "pkg-config statique: $STATIC_LIBS"; echo "Cible: $TARGET / host $HOST"; echo "Smoke ELF: $BIN"; echo "Build: SUCCESS"; echo "Exécution PS4: NON TESTÉE"
} | tee "$LOG/curl-summary.txt"
