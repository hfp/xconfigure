#!/usr/bin/env bash
###############################################################################
# Copyright (c) Intel Corporation - All rights reserved.                      #
# This file is part of the XCONFIGURE project.                                #
#                                                                             #
# For information on the license, see the LICENSE file.                       #
# Further information: https://github.com/hfp/xconfigure/                     #
# SPDX-License-Identifier: BSD-3-Clause                                       #
###############################################################################
# Hans Pabst (Intel Corp.)
###############################################################################
# shellcheck disable=SC2012,SC2086,SC2164

if [ "" = "$1" ]; then PRFX=gnu; else PRFX=$1; shift; fi
HERE=$(cd "$(dirname "$0")" && pwd -P)
# target flags and their name (e.g., sapphirerapids): XCFG_TARGET selects a target other than
# this system (e.g., x86-64-v3), XCFG_ARCH overrides the name
if [ "aarch64" = "$(uname -m)" ]; then TARGET="-mcpu=${XCFG_TARGET:-native}";
elif [ "${XCFG_TARGET}" ]; then TARGET="-march=${XCFG_TARGET}";
else TARGET="-march=native -mtune=native"; fi
# shellcheck disable=SC2086
ARCH=${XCFG_ARCH:-$(echo | gcc ${TARGET} -x c -E -v - 2>&1 | grep -m1 "/cc1 " | grep -o -E " -m(cpu|arch)=[^ +]*" | head -n1 | cut -d= -f2)}
ARCH=${ARCH:-$(uname -m)}
DEST=${HERE}/../elpa/${ARCH}/${PRFX}

if [[ (! -e "${HERE}/configure") && (! -e "${HERE}/autogen.sh") ]] || [ "${HERE}" != "$(pwd -P)" ]; then
  echo "Error: XCONFIGURE scripts must be located and executed in the application folder!"
  exit 1
fi

if [ "${HERE}" = "${DEST}" ]; then
  echo "Warning: ELPA source directory equals installation folder!"
  read -p "Are you sure? Y/N" -n 1 -r
  if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    exit 1
  fi
fi

# attempt to detect MKLROOT
if [ "" = "${MKLROOT}" ]; then
  if [ -e /opt/intel/oneapi/mkl/latest/include/mkl.h ]; then
    MKLROOT=/opt/intel/oneapi/mkl/latest
  fi
fi
if [ "" = "${MKLROOT}" ]; then
  MKL_INCFILE=$(ls -1 /usr/include/mkl/mkl.h 2>/dev/null | head -n1)
  if [ "" != "${MKL_INCFILE}" ]; then
    MKLROOT=$(dirname "${MKL_INCFILE}")/../..
  fi
fi

if [ "${XCFG_TARGET}" ]; then  # the target's instruction sets as the compiler defines them
  # shellcheck disable=SC2086
  if [ "" = "$(gcc ${TARGET} -x c -dM -E - </dev/null | grep "__AVX512F__ 1")" ]; then CONFOPTS="--disable-avx512"; fi
elif [ -e /proc/cpuinfo ] && [ "" = "$(grep -m1 flags /proc/cpuinfo | grep avx512f)" ]; then
  CONFOPTS="--disable-avx512"
elif [ "Darwin" = "$(uname)" ] && [ "x86_64" = "$(uname -m)" ] && \
     [ "" = "$(sysctl -a machdep.cpu.leaf7_features | grep AVX512F)" ];
then
  CONFOPTS="--disable-avx512"
fi

CONFOPTS+=" --without-threading-support-check-during-build"
CONFOPTS+=" --disable-single-precision --disable-skew-symmetric-support"
CONFOPTS+=" --disable-scalapack-tests --without-test-programs"
CONFOPTS+=" --disable-fortran-tests --enable-Fortran-tests"
CONFOPTS+=" --disable-c-tests --disable-cpp-tests"

MKL_OMPRTL="gnu_thread"
MKL_FCRTL="gf"
MKL_BITS="lp64"

FLAGS="-I${MKLROOT}/include -O3 ${TARGET}"
if [ "0" != "${OMP}" ]; then
  CONFOPTS+=" --enable-openmp"
fi

export CFLAGS="${FLAGS}"
export CXXFLAGS="${CFLAGS}"
export FCFLAGS="${FLAGS} -I${MKLROOT}/include/intel64/${MKL_BITS}"
export LIBS="-lmkl_${MKL_FCRTL}_${MKL_BITS} -lmkl_core -lmkl_${MKL_OMPRTL} -Wl,--as-needed -lgomp -lm -Wl,--no-as-needed"
export SCALAPACK_LDFLAGS="-lmkl_scalapack_${MKL_BITS} -lmkl_blacs_intelmpi_${MKL_BITS}"
export LDFLAGS="-L${MKLROOT}/lib/intel64"

export AR="gcc-ar"
export FC="mpif90"
export CC="mpicc"
export CXX="mpicxx"

export F77=${FC} F90=${FC} MPIFC=${FC} MPICC=${CC}
export MPIF77=${F77} MPIF90=${F90} MPICXX=${CXX}
export F77FLAGS=${FCFLAGS}
export F90FLAGS=${FCFLAGS}
export FFLAGS=${FCFLAGS}

# Development versions may require autotools mechanics
if [ -e "${HERE}/autogen.sh" ]; then
  if command -v libtoolize >/dev/null; then libtoolize; fi
  ./autogen.sh
fi

if [ ! -e "${HERE}/remove_xcompiler" ]; then
  echo "#!/usr/bin/env bash" > "${HERE}/remove_xcompiler"
  echo "remove=(-Xcompiler)" >> "${HERE}/remove_xcompiler"
  echo "\${@/\${remove}}" >> "${HERE}/remove_xcompiler"
  chmod +x "${HERE}/remove_xcompiler"
fi

./configure --disable-option-checking \
  --disable-dependency-tracking \
  --host=x86_64-unknown-linux-gnu \
  --disable-mpi-module \
  --prefix="${DEST}" ${CONFOPTS} "$@"

if [ -e "${HERE}/src/GPU/vendor_agnostic_general_layer_template.F90" ] && command -v patch >/dev/null; then
  if patch -p0 --dry-run ${HERE}/src/GPU/vendor_agnostic_general_layer_template.F90 ${HERE}/vendor_agnostic_general_layer_template.F90.diff >/dev/null; then
    patch -p0 ${HERE}/src/GPU/vendor_agnostic_general_layer_template.F90 ${HERE}/vendor_agnostic_general_layer_template.F90.diff
  fi
fi

if [ -e "${HERE}/Makefile" ]; then
  TARGET=$(sed -n 's/\(libelpa_..*_public.la\):..*/\1/p' ${HERE}/Makefile)
  sed -i "s/all-am:\(.*\)\$(PROGRAMS)\(.*\)/all-am:\1\2/" ${HERE}/Makefile
  sed -i "s/all-am:\(.*\)\$(LTLIBRARIES)\(.*\)/all-am:\1\2/" ${HERE}/Makefile
  sed -i "s/all-am:\(.*\)/all-am: ${TARGET}\1/" ${HERE}/Makefile
fi
