# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_EXT=1
DISTUTILS_USE_PEP517=meson-python
PYTHON_COMPAT=( python3_{12..15} )

inherit distutils-r1 git-r3 pypi

DESCRIPTION="A fast, fully typed HTML toolkit for Python, powered by a C-accelerated core"
HOMEPAGE="
	https://github.com/tox-dev/turbohtml/
	https://pypi.org/project/turbohtml/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64"

BDEPEND="
	>=dev-build/meson-1.12.1
	test? (
		dev-python/coverage[${PYTHON_USEDEP}]
		dev-python/docutils[${PYTHON_USEDEP}]
		dev-python/elementpath[${PYTHON_USEDEP}]
		dev-python/beautifulsoup4[${PYTHON_USEDEP}]
		dev-python/chardet[${PYTHON_USEDEP}]
		dev-python/charset-normalizer[${PYTHON_USEDEP}]
		dev-python/cssselect[${PYTHON_USEDEP}]
		dev-python/feedparser[${PYTHON_USEDEP}]
		dev-python/html5lib[${PYTHON_USEDEP}]
		dev-python/httpx2[${PYTHON_USEDEP}]
		dev-python/jinja2[${PYTHON_USEDEP}]
		dev-python/linkify-it-py[${PYTHON_USEDEP}]
		dev-python/lxml[${PYTHON_USEDEP}]
		dev-python/markdown-it-py[${PYTHON_USEDEP}]
		dev-python/pandas[${PYTHON_USEDEP}]
		dev-python/pyquery[${PYTHON_USEDEP}]
		dev-python/soupsieve[${PYTHON_USEDEP}]
		>=dev-python/pytest-9.1.1[${PYTHON_USEDEP}]
		dev-python/pytest-mock[${PYTHON_USEDEP}]
		dev-python/tenacity[${PYTHON_USEDEP}]
		dev-python/tinycss2[${PYTHON_USEDEP}]
		dev-python/typing-extensions[${PYTHON_USEDEP}]
	)
"

EPYTEST_PLUGINS=( pytest-mock )
EPYTEST_XDIST=1
distutils_enable_tests pytest

src_prepare() {
	default
	# 1.16.5 switched the PEP 517 backend to python_sbom.backend — a wrapper
	# that delegates to mesonpy and writes a PEP 770 SBOM into the wheel
	# (python-sbom is unpackaged). mesonpy builds an identical wheel minus
	# the SBOM metadata.
	sed -i -e 's/^build-backend = "python_sbom\.backend"$/build-backend = "mesonpy"/' pyproject.toml || die
}

EPYTEST_IGNORE=(
	# require pyperf + pytest-codspeed
	tests/benchmarks
	# conformance oracles are git submodules (unicodetools, parse5, wpt, ...)
	tests/conformance
	# module-level raise RuntimeError when their submodule data is absent:
	# tests/_html/url needs conformance/unicodetools, tests/_html/tokenizer
	# needs tests/html5lib-tests
	tests/_html/url/test_idna.py
	# needs pyperf
	tests/test_bench_worker.py
)
EPYTEST_DESELECT=(
	# these resolve real turbohtml module paths via code.co_filename and
	# relative_to() them against the project root; with the meson-python
	# install-layout build the module lives under the workdir install dir,
	# not ${S}, so the comparison raises ValueError ("not in the subpath")
	"tests/test_fuzz_round_trip_cli.py::test_reachability_target_functions_follow_registry[functions-and-class]"
	"tests/test_fuzz_round_trip_cli.py::test_reachability_target_functions_follow_registry[partial-and-alias]"
	"tests/test_fuzz_round_trip_cli.py::test_reachability_target_functions_follow_registry[protocol-stubs]"
	tests/test_fuzz_round_trip_cli.py::test_reachability_uses_public_function_source
	"tests/test_fuzz_round_trip_cli.py::test_reachability_unreached_names_zero_coverage[all-reached]"
	"tests/test_fuzz_round_trip_cli.py::test_reachability_unreached_names_zero_coverage[callback-unreached]"
	"tests/test_fuzz_round_trip_cli.py::test_reachability_unreached_names_zero_coverage[exports-unreached]"
	tests/test_fuzz_round_trip_cli.py::test_reachability_matches_path_suffix_only
	"tests/test_fuzz_round_trip_cli.py::test_reachability_cli[every-floor-met]"
	"tests/test_fuzz_round_trip_cli.py::test_reachability_cli[one-target-without-data]"
	# strict xfails expecting legacy chardet/bs4 detectors to misdecode a
	# CP1252 fixture; the tree's chardet 6.x / bs4 4.15 preserve the
	# accented text, so they XPASS (upstream locks chardet>=7.7, tree has
	# no 7.x to floor to)
	"tests/test_detect.py::test_encoding_result_chardet_detect_preserves_decoded_text[chardet-detect-legacy]"
	"tests/test_detect.py::test_encoding_result_chardet_stream_preserves_decoded_text[chardet-stream-legacy]"
	"tests/test_detect.py::test_encoding_result_bs4_preserves_decoded_text[bs4-legacy]"
)

src_unpack() {
	default

	if use test; then
		# html5lib-test
		local EGIT_REPO_URI="https://github.com/html5lib/html5lib-tests"
		local EGIT_CHECKOUT_DIR="${S}/tests/html5lib-tests"
		local EGIT_COMMIT="9fb614afaa42ce8787840f057b32084308e76549"

		git-r3_src_unpack
	fi
}
