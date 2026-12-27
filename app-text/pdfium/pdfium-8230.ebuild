# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DESCRIPTION="Google's PDF rendering engine (standalone source build)"
HOMEPAGE="https://pdfium.googlesource.com"

inherit flag-o-matic git-r3 ninja-utils

# Latest chromium version
CHROMIUM_VERSION="162.0.${PV}.0"
TEST_FONT="cd96fc55dc243f6c6f4cb63ad117cad6cd48dceb"
RUST_TOOLCHAIN="rust-toolchain-b8794ab3b96cbe1cd0698ecec35b7ffcedc9e995-1-llvmorg-24-init-22876-g87a9299d.tar.xz"

EGIT_REPO_URI="https://pdfium.googlesource.com/pdfium.git"
EGIT_BRANCH="chromium/${PV}"
EGIT_COMMIT="2be387ab2df44893ceeafda0a692c20c48bad941"

SRC_URI="
	https://storage.googleapis.com/chromium-browser-clang/Linux_x64/${RUST_TOOLCHAIN} -> ${P}-rust-toolchain.tar.xz
	test? ( https://chromium-fonts.storage.googleapis.com/${TEST_FONT} -> chromium-testfonts-${TEST_FONT}.tar.gz )
"

LICENSE="BSD"
SLOT="0/${PV}"
KEYWORDS="~amd64"
IUSE="test"
RESTRICT="!test? ( test )"

BDEPEND="
	dev-build/gn
	test? (
		dev-cpp/gtest
		dev-cpp/simdutf
	)
"
DEPEND="
	dev-cpp/fast_float
	dev-libs/glib
	dev-libs/icu
	media-libs/freetype
	media-libs/harfbuzz
	media-libs/lcms
	media-libs/libjpeg-turbo
	media-libs/openjpeg
	virtual/zlib
"
RDEPEND="${DEPEND}"
PATCHES=(
	"${FILESDIR}"/pdfium-public_headers.patch
	"${FILESDIR}"/shared_library.patch
	"${FILESDIR}"/pdfium-8230-abseil-crc-vpclmul.patch
)

CHROMIUM_REPO="https://chromium.googlesource.com"

fetch() {
	local url="${1}"
	local path="${2}"
	local name="${3}"

	local EGIT_BRANCH=""
	local EGIT_REPO_URI="${url}"
	local EGIT_CHECKOUT_DIR="${S}/${path}"
	local EGIT_COMMIT=$(awk -F\' "\$2 == \"${name}_revision\" && NF == 5 {print \$4}" "${S}"/DEPS)

	git-r3_src_unpack
}

src_unpack() {
	# pdfium
	git-r3_src_unpack
	# build
	fetch "${CHROMIUM_REPO}/chromium/src/build" build build
	# abseil-cpp
	fetch "${CHROMIUM_REPO}/chromium/src/third_party/abseil-cpp" third_party/abseil-cpp abseil
	# dragonbox
	fetch "${CHROMIUM_REPO}/external/github.com/jk-jeon/dragonbox" third_party/dragonbox/src dragonbox
	# highway
	fetch "${CHROMIUM_REPO}/external/github.com/google/highway" third_party/highway/src highway
	# rust crates (png codec, cxx bindings) - required since pdfium 8218
	fetch "${CHROMIUM_REPO}/chromium/src/third_party/rust" third_party/rust rust

	# chromium's prebuilt rust toolchain (nightly rustc, bindgen, custom std)
	mkdir -p "${S}"/third_party/rust-toolchain || die
	( cd "${S}"/third_party/rust-toolchain && unpack ${P}-rust-toolchain.tar.xz ) || die

	if use test; then
		# gtest
		fetch "${CHROMIUM_REPO}/external/github.com/google/googletest" third_party/googletest/src gtest

		# test_fonts
		fetch "${CHROMIUM_REPO}/chromium/src/third_party/test_fonts" third_party/test_fonts test_fonts
		tar xf "${DISTDIR}"/chromium-testfonts-${TEST_FONT}.tar.gz -C "${S}"/third_party/test_fonts || die
	fi

	# generate_shim_headers
	mkdir -p "${S}"/tools/generate_shim_headers || die
	cp "${FILESDIR}"/generate_shim_headers.py "${S}"/tools/generate_shim_headers || die
}

src_prepare() {
	default

	# Unbundle packages
	local unbundle=(
		icu
		simdutf
	)

	for pkg in "${unbundle[@]}"; do
		mkdir -p third_party/"${pkg}" || die
		ln -sf "${S}/build/linux/unbundle/${pkg}.gn" "${S}/third_party/${pkg}/BUILD.gn" || die
	done

	# Use system fast_float
	mkdir -p third_party/fast_float/src/include/
	ln -sf /usr/include/fast_float third_party/fast_float/src/include/

	# https://pdfium.googlesource.com/pdfium/+/2ca2e91deab056540c3e05049b4a6029c262ec90
	sed -ri \
		-e 's/(script_executable) = "(.+)"/\1 = "python3"/' "${S}/.gn" || die

	# Remove test dependencies
	if ! use test; then
		sed -i \
			-e '/\/\/third_party\/test_fonts/d' \
			-e '/\/\/third_party\/simdutf/d' \
			"${S}"/testing/BUILD.gn || die
	fi

	# Drop the libjpeg_turbo headers dep: gn refuses to generate without
	# third_party/libjpeg_turbo/BUILD.gn, but the target is a headers-only
	# source_set and jpeg_common.h spells its includes system-style
	# (<jpeglib.h>), which media-libs/libjpeg-turbo already provides. Active
	# on Linux whenever pdf_enable_rust_jpeg is false (our config).
	sed -i '/third_party\/libjpeg_turbo:libjpeg_headers/d' \
		"${S}"/core/fxcodec/BUILD.gn || die
}

src_configure() {
	# https://crbug.com/402282789 - GCC fp-contract breaks PDFium rendering
	# (mirrors pypdfium2's setupsrc/build_native.py).
	append-cppflags -ffp-contract=off
	echo "build_with_chromium = false" > "${S}"/build/config/gclient_args.gni

	# Custom GCC toolchain honoring the user's *FLAGS from the environment
	# (mirrors pypdfium2's setupsrc/build_native.py).
	mkdir -p "${S}"/build/toolchain/linux/custom || die
	cat > "${S}"/build/toolchain/linux/custom/BUILD.gn <<- EOF || die
		import("//build/toolchain/gcc_toolchain.gni")

		gcc_toolchain("default") {
			cc = "gcc"
			cxx = "g++"
			ld = cxx

			ar = "ar"
			nm = "nm"
			readelf = "readelf"

			extra_cflags = getenv("CFLAGS")
			extra_cppflags = getenv("CPPFLAGS")
			extra_cxxflags = getenv("CXXFLAGS")
			extra_ldflags = getenv("LDFLAGS")

			toolchain_args = {
				current_cpu = current_cpu
				current_os = current_os
			}
		}
	EOF

	# Define GN build arguments
	local gn_args=(
		"is_clang=false"
		"use_lld=false"
		"is_debug=false"
		"pdf_enable_brotli=false"
		"pdf_enable_v8=false"
		"pdf_enable_xfa=false"
		"pdf_use_libyuv=false"
		"enable_rust=true"
		"is_component_build=false"
		"pdf_is_standalone=true"
		"treat_warnings_as_errors=false"
		"use_cxx23=false"
		"use_custom_libcxx=false"
		"use_glib=true"
		"pdf_use_partition_alloc=false"
		"pdf_use_skia=false"
		"use_sysroot=false"
		"use_system_freetype=true"
		"pdf_bundle_freetype=false"
		"use_system_harfbuzz=true"
		"use_system_lcms2=true"
		"use_system_libjpeg=true"
		"use_system_libopenjpeg2=true"
		"use_system_zlib=true"
		"custom_toolchain=\"//build/toolchain/linux/custom:default\""
		"host_toolchain=\"//build/toolchain/linux/custom:default\""
	)
	# Generate build files using GN
	gn gen out/Release --args="${gn_args[*]}" || die
}

src_compile() {
	local -a targets=( pdfium )
	if use test ; then
		targets+=( pdfium_unittests )
	fi

	eninja -C out/Release ${targets[@]} || die
}

src_test() {
	local skip_tests=(
		# May fail with system zlib (produces different results)
		FlateModule.Encode
		# May fail with use_custom_libcxx=false
		RetainPtr.SetContains
	)
	local test_filter="-$(IFS=:; printf '%s' "${skip_tests[*]}")"

	out/Release/pdfium_unittests --gtest_filter="${test_filter}" || die "Tests failed!"
}

src_install() {
	# Manual installation of headers and library
	dolib.so out/Release/libpdfium.so

	insinto /usr/include/pdfium
	doins public/*.h
	insinto /usr/include/pdfium/cpp
	doins public/cpp/*.h

	dodir /usr/$(get_libdir)/pkgconfig
	sed \
		-e "s/@LIBDIR@/$(get_libdir)/" \
		-e "s/@VERSION@/${CHROMIUM_VERSION}/" \
		"${FILESDIR}"/libpdfium.pc.in > "${ED}/usr/$(get_libdir)/pkgconfig/libpdfium.pc" || die
}
