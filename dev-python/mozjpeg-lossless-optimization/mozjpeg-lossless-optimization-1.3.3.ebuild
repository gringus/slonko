# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
DISTUTILS_EXT=1
PYTHON_COMPAT=( python3_{12..15} )

inherit distutils-r1 pypi

DESCRIPTION="Lossless JPEG optimizer binding the bundled mozjpeg via cffi"
HOMEPAGE="https://github.com/wanadev/mozjpeg-lossless-optimization"
# PyPI sdist ships the vendored mozjpeg C sources but omits the test fixture
# image; fetch it from the immutable v1.3.3 tag.
SRC_URI="
	$(pypi_sdist_url)
	test? (
		https://raw.githubusercontent.com/wanadev/mozjpeg-lossless-optimization/v${PV}/tests/image.jpg
			-> ${P}-image.jpg
	)
"

LICENSE="BSD IJG ZLIB"
SLOT="0"
KEYWORDS="~amd64"

RDEPEND="
	dev-python/cffi[${PYTHON_USEDEP}]
"
BDEPEND="
	dev-build/cmake
	dev-python/cffi[${PYTHON_USEDEP}]
"

DOCS=( README.rst )

EPYTEST_PLUGINS=( )
distutils_enable_tests pytest

python_test() {
	rm -rf mozjpeg_lossless_optimization || die
	epytest tests
}

src_prepare() {
	default
	if use test; then
		cp "${DISTDIR}/${P}-image.jpg" tests/image.jpg || die
	fi
}
