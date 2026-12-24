# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# Modeled after net-misc/curl (configure-driven, USE-switchable protocols), but
# per the fork's CMakeLists.txt the following are hardcoded and NOT switchable:
# - always on:  BoringSSL TLS (fork-patched), HTTP/2, HTTP/3 + proxy-HTTP/3
#               (ngtcp2/nghttp3, fork-patched), ECH, IPv6, c-ares resolver
#               (threaded resolver off), brotli (fork-patched), zstd,
#               websockets, alt-svc, hsts, httpsrr, ssls-export,
#               SSLKEYLOGFILE (HAVE_KEYLOG_CALLBACK, auto-detected)
# - always off: libpsl, LDAP/LDAPS, libssh2, built-in manual
# Only idn (USE_LIBIDN2) is an upstream option; protocols, kerberos, gsasl and
# debug stay at curl defaults, so they are exposed as USE flags like net-misc/curl.
# Fork-patched dependencies (brotli, boringssl, nghttp3, ngtcp2) are built
# statically in ${S}/deps or the boringssl source dir; unpatched ones (zlib,
# zstd, nghttp2, c-ares) come from the system.

inherit autotools cmake flag-o-matic multiprocessing

DESCRIPTION="An active fork of curl-impersonate with more versions and build targets"
HOMEPAGE="https://github.com/lexiforest/curl-impersonate"
BORINGSSL_SHA="156c7b75ae9b8c3b3f847acf264f17594c3859fb"
CURL_VERSION="curl-8_23_0"
# Needed for HTTP/3. Versions + patches are what the fork's CMakeLists pins;
# curl.patch uses APIs (nghttp3_settings_entry, ngtcp2_transport_params_raw) that
# only exist after patches/nghttp3.patch and patches/ngtcp2.patch are applied.
NGHTTP3_PV="1.15.0"
NGTCP2_PV="1.20.0"
# brotli is fork-patched (patches/brotli.patch), so it cannot be a system dep.
BROTLI_PV="1.2.1"
SRC_URI="https://github.com/lexiforest/${PN}/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz
	https://github.com/google/boringssl/archive/${BORINGSSL_SHA}.tar.gz -> boringssl-${BORINGSSL_SHA}.tar.gz
	https://github.com/curl/curl/archive/${CURL_VERSION}.tar.gz -> ${CURL_VERSION//_/.}.tar.gz
	https://github.com/google/brotli/archive/refs/tags/v${BROTLI_PV}.tar.gz -> brotli-${BROTLI_PV}.tar.gz
	https://github.com/ngtcp2/nghttp3/releases/download/v${NGHTTP3_PV}/nghttp3-${NGHTTP3_PV}.tar.xz
	https://github.com/ngtcp2/ngtcp2/releases/download/v${NGTCP2_PV}/ngtcp2-${NGTCP2_PV}.tar.xz"

# MIT: the fork, brotli, nghttp3, ngtcp2; curl: the embedded curl code;
# Apache-2.0: the pinned boringssl (relicensed upstream, per its LICENSE).
LICENSE="MIT"
# BSD-4: tests/server/tftpd.c and tests/perf/urlparser.c (same as net-misc/curl)
LICENSE+=" curl Apache-2.0 test? ( BSD-4 )"
SLOT="0"
KEYWORDS="~amd64"
IUSE="+clients debug +ftp +gopher +idn +imap kerberos +pop3 sasl-scram +smtp +telnet +tftp test"
RESTRICT="!test? ( test )"

# Defaults mirror the fork's release builds: all protocols, idn on (Linux),
# kerberos/gsasl off (curl's cmake defaults, not set by the fork).
# nghttp2: fork pins <=1.64 — 1.65 removed RFC 7540 priority, making
# nghttp2_submit_priority (used by curl.patch's legacy-priority impersonation
# profiles) a no-op. System nghttp2 is a deliberate shared dep, so >=1.65
# silently loses legacy priority. https://nghttp2.org/blog/2025/03/02/nghttp2-v1-65-0/
RDEPEND="
	app-misc/ca-certificates
	>=net-dns/c-ares-1.16.0:=
	idn? ( net-dns/libidn2:= )
	kerberos? ( virtual/krb5 )
	net-libs/nghttp2:=
	sasl-scram? ( net-misc/gsasl )
	virtual/zlib
	app-arch/zstd:=
"
DEPEND="${RDEPEND}"
# The autotools/cmake eclasses also set BDEPEND (autoconf-automake-libtool,
# ninja, >=cmake floor); PMS 10.2 accumulates eclass-defined values after the
# ebuild's own, so a plain assignment keeps them.
# nghttp2[utils] provides nghttpx, the HTTP/2/HTTP/3 proxy the test suite uses
BDEPEND="
	virtual/pkgconfig
	test? (
		dev-lang/perl
		sys-apps/diffutils
		>=net-libs/nghttp2-1.15.0:=[utils]
	)
"

DOCS=( README.md )

# Skips the fork's CMake superbuild: builds the fork-patched deps statically
# (nghttp3/ngtcp2 against the same boringssl, so HTTP/3 never pulls a second,
# system TLS library into the process), then curl with the patches, mirroring
# the fork's configure flags.

src_prepare() {
	# The fork's own patches ship inside the source tarball under patches/.
	mv "${WORKDIR}/brotli-${BROTLI_PV}" "${S}/" || die
	pushd "brotli-${BROTLI_PV}" || die
	eapply ../patches/brotli.patch
	popd || die
	mv "${WORKDIR}/boringssl-${BORINGSSL_SHA}" "${S}/" || die
	pushd "boringssl-${BORINGSSL_SHA}" || die
	eapply ../patches/boringssl.patch
	# cmake_src_prepare uses $PWD as CMAKE_USE_DIR; keeps cmake_src_configure/compile
	# pointed at the boringssl tree (and gives it the usual eclass QA treatment).
	cmake_src_prepare
	popd || die
	mv "${WORKDIR}/curl-${CURL_VERSION}" "${S}/${CURL_VERSION}" || die
	pushd "${CURL_VERSION}" || die
	eapply ../patches/curl.patch
	# net-misc/curl's flag-handling patch: curl's compiler-detection macros
	# append their own -g/-O flags after the user's CFLAGS (last -O wins on
	# gcc, downgrading e.g. -O3). Targets survive the fork's curl.patch.
	eapply "${FILESDIR}/curl-respect-cflags-3.patch"
	# curl.patch renames the library to libcurl-impersonate.la but misses the
	# test-tree LDADD references (tests/libtest, tests/perf, tests/tunit);
	# eautoreconf below regenerates the Makefiles.
	sed -i 's|/lib/libcurl\.la|/lib/libcurl-impersonate.la|g' \
		tests/libtest/Makefile.am tests/perf/Makefile.am tests/tunit/Makefile.am || die
	# ... and the tool to curl-impersonate, which runtests.pl keeps resolving via
	# the stock ../src/curl default in globalconfig.pm ("could not get curl version").
	sed -i 's|"curl"\.exe_ext|"curl-impersonate".exe_ext|' tests/globalconfig.pm || die
	grep -q '"curl-impersonate".exe_ext' tests/globalconfig.pm || die "tool-name sed was a no-op"
	# The fork deliberately never sends the stock default "Accept: */*" header
	# (impersonation profiles add their own), so drop those expectation lines from
	# the request-verification sections (protocol/proxy) of the test data; %CR is
	# the literal CRLF marker used by sections without crlf="headers".
	local n=$(cat tests/data/test[0-9]* | grep -cE '^Accept: \*/\*(%CR)?[[:space:]]*$')
	sed -i -s -E \
		-e '/<(protocol|proxy)[ >]/,/<\/(protocol|proxy)>/{/^Accept: \*\/\*(%CR)?[[:space:]]*$/d}' \
		tests/data/test[0-9]* || die
	[[ $(cat tests/data/test[0-9]* | grep -cE '^Accept: \*/\*(%CR)?[[:space:]]*$') -lt $n ]] || \
		die "Accept-strip sed was a no-op"
	eautoreconf
	popd || die
	mv "${WORKDIR}/nghttp3-${NGHTTP3_PV}" "${WORKDIR}/ngtcp2-${NGTCP2_PV}" "${S}/" || die
	# not vanilla — see the NGHTTP3_PV note above
	pushd "nghttp3-${NGHTTP3_PV}" || die
	eapply ../patches/nghttp3.patch
	popd || die
	pushd "ngtcp2-${NGTCP2_PV}" || die
	eapply ../patches/ngtcp2.patch
	popd || die
	default
}

src_configure() {
	pushd "boringssl-${BORINGSSL_SHA}" || die
	# boringssl hardcodes -Werror via add_compile_options (C_CXX_WARNINGS), which
	# bypasses CMAKE_*_FLAGS — a -Wno-error flag can't reach it, so strip it here.
	sed -re 's|-Werror||g' -i CMakeLists.txt || die
	local mycmakeargs=(
		-DBUILD_SHARED_LIBS=OFF
		-DCMAKE_POSITION_INDEPENDENT_CODE=ON
		# only libssl/libcrypto are consumed; skips the gtest/benchmark test build
		-DBUILD_TESTING=OFF
	)
	cmake_src_configure
	popd || die
}

src_compile() {
	# Staging prefix for the embedded static libs; curl's --with-<lib> probes look
	# in <path>/lib, so force libdir to lib (not lib64).
	local deps="${S}/deps"
	local bs="${S}/boringssl-${BORINGSSL_SHA}"
	local jobs="$(get_makeopts_jobs)"

	# Fork's superbuild targets ssl+crypto only; those are the only libs we copy.
	pushd "boringssl-${BORINGSSL_SHA}" || die
	cmake_src_compile ssl crypto
	popd || die
	mkdir "boringssl-${BORINGSSL_SHA}/lib" || die
	cp "boringssl-${BORINGSSL_SHA}_build"/*.a "boringssl-${BORINGSSL_SHA}/lib" || die

	# Shared embed policy for the static deps (same flags the fork's CMakeLists
	# passes per dep): PIC, no distro build type, staged into ${deps}.
	local -a dep_cmake=(
		-DCMAKE_BUILD_TYPE=None
		-DCMAKE_INSTALL_PREFIX="${deps}"
		-DCMAKE_INSTALL_LIBDIR="${deps}/lib"
		-DCMAKE_POSITION_INDEPENDENT_CODE=ON
	)
	build_dep() {
		pushd "$1" || die
		shift
		cmake -S . -B build "${dep_cmake[@]}" "$@" || die
		cmake --build build -j "${jobs}" || die
		cmake --install build || die
		popd || die
	}

	# brotli: same flags the fork's CMakeLists passes
	build_dep "brotli-${BROTLI_PV}" \
		-DBUILD_SHARED_LIBS=OFF \
		-DBROTLI_BUILD_TOOLS=OFF

	build_dep "nghttp3-${NGHTTP3_PV}" \
		-DENABLE_LIB_ONLY=ON -DENABLE_SHARED_LIB=OFF -DENABLE_STATIC_LIB=ON \
		-DBUILD_TESTING=OFF
	# fork's guard: patched header must win over any generated copy
	cp "nghttp3-${NGHTTP3_PV}/lib/includes/nghttp3/nghttp3.h" \
		"${deps}/include/nghttp3/nghttp3.h" || die
	grep -q nghttp3_settings_entry "${deps}/include/nghttp3/nghttp3.h" || \
		die "nghttp3.patch did not apply (no nghttp3_settings_entry)"

	build_dep "ngtcp2-${NGTCP2_PV}" \
		-DENABLE_LIB_ONLY=ON -DENABLE_SHARED_LIB=OFF -DENABLE_STATIC_LIB=ON \
		-DENABLE_OPENSSL=OFF -DENABLE_BORINGSSL=ON -DENABLE_PICOTLS=OFF \
		-DENABLE_WOLFSSL=OFF -DENABLE_GNUTLS=OFF \
		-DBORINGSSL_INCLUDE_DIR="${bs}/include" \
		-DBORINGSSL_LIBRARIES="${bs}/lib/libssl.a;${bs}/lib/libcrypto.a" \
		-DBUILD_TESTING=OFF
	grep -q ngtcp2_transport_params_raw "${deps}/include/ngtcp2/ngtcp2.h" || \
		die "ngtcp2.patch did not apply (no ngtcp2_transport_params_raw)"

	pushd "${CURL_VERSION}" || die
	# This configure has to be here to see the libraries just built
	# Banner says curl-impersonate/${PV} instead of /local (macro is #ifndef-guarded,
	# cmake superbuild passes it the same way). Backslash-escaped quotes are
	# required: plain quotes get stripped by shell quote removal somewhere in the
	# make pipeline (macro becomes a bare ${PV} number -> compile error), while
	# gcc consumes \"${PV}\" as a string; the "missing terminating" warning it
	# prints is cosmetic.
	append-cppflags "-DCURL_IMPERSONATE_VERSION=\\\"${PV}\\\""
	# Pin the C++ runtime to libstdc++ to match the static boringssl/brotli
	# objects (linked via -lstdc++ below); clang's default libc++ would mix
	# runtimes in one binary.
	append-cxxflags -stdlib=libstdc++
	# boringssl is C++ but curl links as C, so -lstdc++ can only enter via
	# LDFLAGS — which lands BEFORE configure's conftest objects. GNU ld's
	# --as-needed then drops it (nothing references C++ symbols yet) and the
	# SSL_connect probe fails with undefined __cxa_* / std::* refs. mold is
	# order-independent and hides this. Push/pop as-needed around it so only
	# -lstdc++ is exempt.
	append-ldflags "-Wl,--push-state,--no-as-needed" "-lstdc++" "-Wl,--pop-state"
	# The LDFLAGS -lstdc++ alone is not enough for the test-tree binaries: libtool
	# moves it ahead of the pc-file's static -lssl, where --as-needed drops it
	# before libssl.a's C++ objects are pulled. $(LIBS) lands after those, so the
	# late-pulled members resolve. (Was lost to a comment-in-continuation bug
	# until 2.4.2: never put comments inside an econf line continuation.)
	# --disable-docs: nothing consumes the generated docs (src_install deletes man/)
	econf \
		$(use_enable debug) \
		$(use_enable ftp) \
		$(use_enable gopher) \
		$(use_enable imap) \
		$(use_enable pop3) \
		$(use_enable smtp) \
		$(use_enable telnet) \
		$(use_enable tftp) \
		--with-brotli="${deps}" \
		--with-ca-bundle="${EPREFIX}/etc/ssl/certs/ca-certificates.crt" \
		--with-ca-path="${EPREFIX}/etc/ssl/certs" \
		--with-nghttp2="${EPREFIX}/usr/$(get_libdir)" \
		--with-nghttp3="${deps}" \
		--with-ngtcp2="${deps}" \
		--with-openssl="${S}/boringssl-${BORINGSSL_SHA}" \
		$(use_with idn libidn2) \
		$(use_with kerberos gssapi "${EPREFIX}/usr") \
		$(use_with sasl-scram libgsasl) \
		--with-zlib \
		--with-zstd \
		--enable-ares \
		--disable-threaded-resolver \
		--enable-ech \
		--enable-httpsrr \
		--without-test-caddy \
		--without-test-httpd \
		--without-test-h2o \
		$(use_with test test-nghttpx "${BROOT}/usr/bin/nghttpx") \
		--enable-ssls-export \
		--enable-ipv6 \
		--enable-proxy-http3 \
		--enable-websockets \
		--disable-ldap \
		--disable-ldaps \
		--disable-manual \
		--disable-docs \
		--disable-static \
		--without-libpsl \
		--without-libssh2 \
		LIBS="-pthread -lstdc++"
	emake
	popd || die
}

src_test() {
	# 241/1083 are enabled: they only fail under FEATURES=network-sandbox (which
	# ebuildtester does not use); net-misc/curl skips them for that reason.
	# Two helper servers never boot in this layout, so their tests skip
	# silently (suite stays green): the HTTP/3 proxy (gentoo's nghttpx is
	# built without QUIC: "QUIC is disabled at compile time") and the
	# socks-uds socksd (workdir UDS path is 118 bytes > the 107-byte
	# sun_path limit; gentoo's tree is one level shallower).
	local tflags="-n -v -a -am -p -j$((2*$(get_makeopts_jobs))) --retry=3"
	# The fork adds CURLOPT_* options and renames outputs (lib, tool, curl-config)
	# without updating curl's self-consistency tests: 745/1912 typecheck-gcc vs
	# curl.h, 1119 symbols-in-versions, 1135 CURL_EXTERN order, 1279 libcurl.def,
	# 1521/1544 setopt/getinfo option inventories, 3214 struct sizes,
	# 1013/1014/1022/1023 --version vs the renamed curl-impersonate-config,
	# 1292 -H "Accept;" removal of the stock Accept header the fork never sends.
	tflags+=" !745 !1013 !1014 !1022 !1023 !1119 !1135 !1279 !1292 !1521 !1544 !1912 !3214"
	# The fork sorts cookies browser-style (longest path first, then oldest
	# first); the stock data expects upstream's path/domain/name order.
	tflags+=" !8 !46 !61 !62 !73 !329 !420 !427 !442 !443 !1216 !1258 !2311"
	# The fork's impersonation header assembly emits User-Agent and custom
	# headers before Host; the stock data expects Host first.
	tflags+=" !184 !185 !1121 !1563 !1802"
	# The fork sends browser-like HTTP2-Settings values on h2c upgrades.
	tflags+=" !1704 !1800"
	# The fork's default-TLS handling omits CURLOPT_SSLVERSION from generated
	# --libcurl code.
	tflags+=" !1679"
	pushd "${CURL_VERSION}" || die
	emake test TFLAGS="$tflags"
	popd || die
}

src_install() {
	pushd "${CURL_VERSION}" || die
	emake DESTDIR="${D}" install
	# Headers would collide with net-misc/curl; the shared lib is the drop-in part.
	# curl-config and libcurl.pc are impersonate-suffixed since the 2.4.0 patch,
	# so they no longer collide with net-misc/curl.
	rm -fR "${D}/usr/share/man" "${D}/usr/share/aclocal" "${D}/usr/include" || die
	find "${ED}" -name '*.la' -delete || die
	popd || die
	if use clients; then
		local bn i
		for i in bin/curl_*; do
			bn=${i##*/}
			newbin "$i" "${bn//_/-}"
		done
	fi
	einstalldocs
}

pkg_postinst() {
	if use debug; then
		ewarn "USE=debug has been selected, enabling debug codepaths and making cURL extra verbose."
		ewarn "Use this _only_ for testing. Debug builds should _not_ be used in anger."
		ewarn "hic sunt dracones; you have been warned."
	fi
}
