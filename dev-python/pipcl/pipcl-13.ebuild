# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=standalone
PYTHON_COMPAT=( python3_{11..15} )

inherit distutils-r1 pypi

DESCRIPTION="Python packaging operations including PEP-517 support"
HOMEPAGE="https://github.com/ArtifexSoftware/pipcl"

LICENSE="AGPL-3"
SLOT="0"
KEYWORDS="~amd64"

RDEPEND="
	dev-python/packaging[${PYTHON_USEDEP}]
	dev-python/pip[${PYTHON_USEDEP}]
"
BDEPEND="
	dev-python/packaging[${PYTHON_USEDEP}]
"

EPYTEST_PLUGINS=( )
distutils_enable_tests pytest

EPYTEST_IGNORE=(
	# pip installs pylint over the network
	tests/test_lint.py
	# pip installs swig over the network
	tests/test_doctest.py
	# needs the third-party piprepo tool
	tests/test_project.py
	tests/test_change_versions.py
)
