# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{11..15} )

inherit distutils-r1 pypi

DESCRIPTION="Collection of font binaries for use in PyMuPDF"
HOMEPAGE="https://github.com/pymupdf/pymupdf-fonts"

LICENSE="OFL-1.1"
SLOT="0"
KEYWORDS="~amd64"

# No test phase: upstream ships no test suite.
