import os
from Cython.Build import cythonize
from setuptools import setup, Extension


PROFILE = os.environ.get("PROFILE", "debug").lower()

if PROFILE not in ("debug", "release"):
    raise SystemExit("PROFILE must be 'debug' or 'release'")

DEBUG = PROFILE == "debug"

if DEBUG:
    compile_args = ["-O0", "-g", "-U_FORTIFY_SOURCE"]
    link_args = []
    directives = {"language_level": "3"}
else:
    compile_args = ["-O3", "-march=native", "-flto", "-fno-semantic-interposition"]
    link_args = ["-flto"]
    directives = {
        "language_level": "3",
        "boundscheck": False,      # no IndexError checks on arrays
        "wraparound": False,       # no negative indexing
        "cdivision": True,         # C division semantics, no ZeroDivisionError check
        "initializedcheck": False,
        "nonecheck": False,
    }



ext = [
    Extension(
        "bls_src_fast",
        ["bls_src_fast.pyx"],
        extra_compile_args=compile_args,
        extra_link_args=link_args,
    )
]

setup(
    name="bls_src_fast",
    # packages=["bls_src_fast"],
    ext_modules=cythonize(
        ext,
        build_dir=f"build/{PROFILE}/cython",
        compiler_directives=directives,
        gdb_debug=DEBUG,
        emit_linenums=True,
    )
)