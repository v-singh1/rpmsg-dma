"""Print build environment assignments from the installed TI Arm64 wheel."""
from importlib.metadata import distribution
from pathlib import Path
from struct import unpack_from

dist = distribution("ti-tvm-am62x")
files = [Path(dist.locate_file(item)) for item in dist.files or []]


def unique_path(suffix):
    matches = sorted({p.resolve() for p in files if p.as_posix().endswith("/" + suffix) and p.is_file()})
    if len(matches) != 1:
        raise SystemExit(f"Expected one installed {suffix}, found {matches}")
    return matches[0]


def is_arm64(lib):
    with lib.open("rb") as stream:
        header = stream.read(20)
    return (len(header) == 20 and header[:6] == b"\x7fELF\x02\x01"
            and unpack_from("<H", header, 18)[0] == 183)


root = unique_path("include/tvm/runtime/module.h").parents[3]
libs = sorted({p.resolve() for p in files if p.name == "libtvm_runtime.so" and is_arm64(p)})
if len(libs) != 1:
    raise SystemExit(f"Expected one installed AArch64 libtvm_runtime.so, found {libs}")
print(f"NEO_TVM_PATH={root}")
print(f"TVM_RUNTIME_LIB={libs[0]}")
# Wheels may install third-party headers under include/ or 3rdparty/.
include_dirs = sorted({p.parent.parent for p in files if p.as_posix().endswith(("/dmlc/logging.h", "/dlpack/dlpack.h"))})
if include_dirs:
    print("CPLUS_INCLUDE_PATH=" + ":".join(map(str, include_dirs)))
