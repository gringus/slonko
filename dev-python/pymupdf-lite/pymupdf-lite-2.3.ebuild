# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=standalone
PYTHON_COMPAT=( python3_{11..15} )

MUPDF_PV=1.28.7
LIBCLANG_PV=18.1.1

inherit distutils-r1 multiprocessing pypi

DESCRIPTION="Lightweight PDF/XPS/ePub rendering library built on MuPDF"
HOMEPAGE="https://github.com/pymupdf/pymupdf"
# setup.py downloads the hard-pinned mupdf source at build time; vendor it
# as a distfile instead.
SRC_URI="
	$(pypi_sdist_url)
	https://mupdf.com/downloads/archive/mupdf-${MUPDF_PV}-source.tar.gz
		-> ${P}-mupdf.tar.gz
	https://files.pythonhosted.org/packages/1d/fc/716c1e62e512ef1c160e7984a73a5fc7df45166f2ff3f254e71c58076f7c/libclang-${LIBCLANG_PV}-py2.py3-none-manylinux2010_x86_64.whl
		-> ${P}-libclang-${LIBCLANG_PV}.whl
	test? (
		https://github.com/user-attachments/files/20862923/test_4457_a.pdf
			-> ${P}-test_4457_a.pdf
		https://github.com/user-attachments/files/20862922/test_4457_b.pdf
			-> ${P}-test_4457_b.pdf
	)
"

LICENSE="AGPL-3"
SLOT="0"
KEYWORDS="~amd64"

BDEPEND="
	app-arch/unzip
	dev-lang/swig
	dev-python/pipcl[${PYTHON_USEDEP}]
	test? (
		dev-python/fonttools[${PYTHON_USEDEP}]
		dev-python/mypy[${PYTHON_USEDEP}]
		dev-python/pandas[${PYTHON_USEDEP}]
		dev-python/pillow[lcms,${PYTHON_USEDEP}]
		dev-python/pymupdf-fonts[${PYTHON_USEDEP}]
		dev-python/psutil[${PYTHON_USEDEP}]
	)
"

EPYTEST_PLUGINS=( pytest-xdist )
EPYTEST_IGNORE=(
	# run third-party linters over the codebase
	tests/test_flake8.py
	tests/test_pylint.py
	tests/test_codespell.py
	# needs the tesseract CLI and its trained data
	tests/test_tesseract.py
)
EPYTEST_DESELECT=(
	# spawns a bare `pytest` subprocess which cannot see the build-tree-only
	# install of pymupdf
	tests/test_general.py::test_4392
	# pip-installs over the network
	tests/test_general.py::test_4533
	tests/test_general.py::test_4702
	tests/test_pixmap.py::test_4445
	tests/test_pixmap.py::test_5082
	# need a git checkout / repo-only files absent from the sdist
	tests/test_general.py::test_open2
	tests/test_release.py::test_release_bug_template
	tests/test_spikes.py::test_spikes
	tests/test_typing.py::test_py_typed
)
distutils_enable_tests pytest

src_unpack() {
	default
	unpack "${P}-mupdf.tar.gz"
	unzip -q -o "${DISTDIR}/${P}-libclang-${LIBCLANG_PV}.whl" -d "${WORKDIR}/libclang-${LIBCLANG_PV}" || die
}

src_prepare() {
	default
	# autovenv creates a venv without system site-packages and then fails to
	# import pipcl/clang there; our build env provides both.
	sed -i -e 's/^autovenv\.enter()$/pass  # Gentoo: build env provides pipcl and clang/' \
		"${WORKDIR}/mupdf-${MUPDF_PV}-source/scripts/wrap/__main__.py" || die
	# mupdf's release build appends its own -O2/-Wl,-s over our flags; keep
	# only the semantically required NDEBUG define.
	sed -i -e '/^else ifeq (\$(build),release)/,/^else ifeq (\$(build),small)/ { s/^  CFLAGS += -pipe -O2 -DNDEBUG$/  CFLAGS += -DNDEBUG/; /^  LDFLAGS += \$(LDREMOVEUNREACH) -Wl,-s$/d }' \
		"${WORKDIR}/mupdf-${MUPDF_PV}-source/Makerules" || die

	if use test; then
		# Pre-seed the test_4457 PDFs so util.download() skips its network
		# fetch (it uses tests/cache/ and skips existing files).
		mkdir -p "${S}"/tests/cache || die
		cp "${DISTDIR}"/${P}-test_4457_a.pdf "${S}"/tests/cache/test_4457_a.pdf || die
		cp "${DISTDIR}"/${P}-test_4457_b.pdf "${S}"/tests/cache/test_4457_b.pdf || die
	fi
}

python_compile() {
	# Build against our pre-extracted mupdf checkout instead of downloading.
	local -x PYMUPDF_SETUP_MUPDF_BUILD="${WORKDIR}/mupdf-${MUPDF_PV}-source"
	local -x PYTHONPATH="${WORKDIR}/libclang-${LIBCLANG_PV}/libclang-${LIBCLANG_PV}.data/platlib"
	distutils-r1_python_compile
}

python_test() {
	# conftest.py pip-installs test deps unless disabled.
	local -x PYMUPDF_SYSINSTALL_ROOT=-
	# Tests self-gate on layout/4llm features absent from the lite package.
	local -x PYMUPDF_TEST_USE_LAYOUT=0 PYMUPDF_TEST_USE_4LLM=0
	# loadscope: one worker per test module - several suites mutate
	# module-level shared state, so tests must keep file order.
	epytest -n "$(makeopts_jobs)" --dist=loadscope tests
}
