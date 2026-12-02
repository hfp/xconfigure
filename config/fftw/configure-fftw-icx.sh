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

if [ "" = "$1" ]; then PRFX=icx; else PRFX=$1; shift; fi
HERE=$(cd "$(dirname "$0")" && pwd -P)
# target flags and their name (e.g., sapphirerapids): XCFG_TARGET selects a target other than
# this system (e.g., x86-64-v3), XCFG_ARCH overrides the name
if [ "${XCFG_TARGET}" ]; then TARGET="-march=${XCFG_TARGET}"; else TARGET="-xHost"; fi
# shellcheck disable=SC2086
ARCH=${XCFG_ARCH:-$(echo | icx ${TARGET} -x c -c -o /dev/null - -### 2>&1 | grep -o -E '"-target-cpu" "[^"]*"' | head -n1 | cut -d'"' -f4)}
ARCH=${ARCH:-$(uname -m)}
DEST=$(cd "${HERE}/.." && pwd -P)/fftw/${ARCH}/${PRFX}
BUILD=build-${ARCH}-${PRFX}

if [ ! -e "${HERE}/api/fftw3.h" ] || [ ! -e "${HERE}/configure" ] || [ "${HERE}" != "$(pwd -P)" ]; then
  echo "Error: XCONFIGURE scripts must be located and executed in the application folder!"
  exit 1
fi

# SIMD codelets for the build host, or for XCFG_TARGET (FFTW dispatches at runtime)
CONFOPTS="--enable-openmp --disable-shared --enable-static --with-pic"
if [ "aarch64" = "$(uname -m)" ]; then
  CONFOPTS+=" --enable-neon"
else
  if [ "${XCFG_TARGET}" ]; then  # the target's instruction sets as the compiler defines them
    # shellcheck disable=SC2086
    CPUFLAGS=" $(icx ${TARGET} -x c -dM -E - </dev/null | sed -n 's/^#define __\(SSE2\|AVX\|AVX2\|AVX512F\)__ 1$/\1/p' | tr '[:upper:]\n' '[:lower:] ') "
  elif [ -e /proc/cpuinfo ]; then
    CPUFLAGS=" $(grep -m1 "^flags" /proc/cpuinfo | cut -d: -f2-) "
  fi
  for SIMD in sse2 avx avx2 avx512f; do
    if [[ "${CPUFLAGS}" == *" ${SIMD} "* ]]; then CONFOPTS+=" --enable-${SIMD%f}"; fi
  done
fi

FLAGS="-O2 ${TARGET}"

mkdir -p "${BUILD}" && cd "${BUILD}" || exit 1
# shellcheck disable=SC2086
"${HERE}/configure" --prefix="${DEST}" --libdir="${DEST}/lib" ${CONFOPTS} \
  CC=icx CFLAGS="${FLAGS} -std=c17" F77=ifx FFLAGS="${FLAGS}" \
  "$@" && \
echo "Next: make -C ${BUILD} install -j $(nproc)"
