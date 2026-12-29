# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..15} )

inherit desktop distutils-r1

DESCRIPTION="Comic and manga converter for e-book readers"
HOMEPAGE="https://github.com/ciromattia/kcc"
SRC_URI="https://github.com/ciromattia/kcc/archive/v${PV}.tar.gz -> ${P}.gh.tar.gz"

LICENSE="ISC"
SLOT="0"
KEYWORDS="~amd64"

# PySide6 is imported unconditionally, even by the CLI (i18n) - a gui USE
# split would be dishonest.
RDEPEND="
	app-arch/7zip[symlink,rar]
	dev-python/natsort[${PYTHON_USEDEP}]
	dev-python/numpy[${PYTHON_USEDEP}]
	dev-python/packaging[${PYTHON_USEDEP}]
	>=dev-python/mozjpeg-lossless-optimization-1.2.0[${PYTHON_USEDEP}]
	dev-python/pillow[${PYTHON_USEDEP}]
	dev-python/psutil[${PYTHON_USEDEP}]
	dev-python/pyside:6[${PYTHON_USEDEP}]
	dev-python/python-slugify[${PYTHON_USEDEP}]
	dev-python/pymupdf-lite[${PYTHON_USEDEP}]
	dev-python/requests[${PYTHON_USEDEP}]
"

# No test phase: upstream ships no test suite (its CI is packaging-only).
DOCS=( README.md )

src_install() {
	distutils-r1_src_install
	doicon icons/comic2ebook.png
	make_desktop_entry kcc "Kindle Comic Converter" comic2ebook Graphics
}

pkg_postinst() {
	elog "MOBI output requires the proprietary, retired Amazon kindlegen"
	elog "binary, which is not packaged. Use EPUB, AZW3 or CBZ output instead."
}
