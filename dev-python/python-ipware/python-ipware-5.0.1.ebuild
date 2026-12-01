# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{10..15} )
DISTUTILS_USE_PEP517=hatchling
inherit distutils-r1

DESCRIPTION="A Python package to retrieve user's IP address"
HOMEPAGE="
	https://github.com/un33k/python-ipware
	https://pypi.org/project/python-ipware/
"
SRC_URI="https://github.com/un33k/python-ipware/archive/v${PV}.tar.gz -> ${P}.gh.tar.gz"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64"

BDEPEND="dev-python/hatch-fancy-pypi-readme[${PYTHON_USEDEP}]"

distutils_enable_tests unittest
