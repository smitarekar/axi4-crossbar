#!/usr/bin/env bash
# Fetches Accellera's uvm-core (real class-based SystemVerilog UVM, not pyuvm)
# and applies the three small patches needed to link it against Verilator.
#
# Verilator has no official UVM DPI backend -- these patches were derived by
# building uvm_pkg.sv with `verilator --binary --timing --vpi` and fixing
# each compile/link failure in turn. None of them touch UVM's behavior; see
# docs/uvm_on_verilator.md for what each one is for and why it's needed.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
export UVM_HOME="${UVM_HOME:-$REPO_ROOT/.uvm-core}"

if [ -d "$UVM_HOME/src/dpi" ]; then
  echo "uvm-core already present at $UVM_HOME"
  exit 0
fi

git clone --quiet --depth 1 https://github.com/accellera-official/uvm-core.git "$UVM_HOME"
DPI="$UVM_HOME/src/dpi"

# 1. macOS ships no <malloc.h>; uvm_dpi.h already includes <stdlib.h>, which
#    covers malloc/free/realloc there, so the extra include is just dropped.
perl -0777 -pi -e 's/#include <malloc\.h>\n//' "$DPI/uvm_dpi.h"

# 2. uvm_common.c uses svScope/svGetScopeFromName (from svdpi.h) and INT_MAX
#    (from limits.h) without including either header, and declares
#    m__uvm_report_dpi with C linkage that Verilator's generated C++ export
#    doesn't match unless wrapped in extern "C".
perl -0777 -pi -e '
  s/(\/\/ Implementation of common methods for DPI\n)/$1\n#include "svdpi.h"\n#include <limits.h>\n/;
  s/(extern void m__uvm_report_dpi\(int,const char\*,const char\*,int,const char\*, int\);)/#ifdef __cplusplus\nextern "C" {\n#endif\n$1\n#ifdef __cplusplus\n}\n#endif/;
' "$DPI/uvm_common.c"

# 3. uvm_hdl.c only ships backdoor-access backends for VCS/Questa/Xcelium and
#    #errors otherwise. Verilator has no equivalent facility, so this swaps
#    in a generic backend (uvm_hdl_verilator.c, next to this script) that
#    reports every path as not-found. Safe as long as nothing calls
#    uvm_hdl_force/deposit/register backdoor access, which a protocol-level
#    (non-register-layer) UVM env has no reason to do.
cp "$(dirname "${BASH_SOURCE[0]}")/uvm_hdl_verilator.c" "$DPI/uvm_hdl_verilator.c"
perl -0777 -pi -e 's/#error "hdl vendor backend is missing"/#include "uvm_hdl_verilator.c"/' "$DPI/uvm_hdl.c"

echo "uvm-core ready at $UVM_HOME (patched for Verilator)"
