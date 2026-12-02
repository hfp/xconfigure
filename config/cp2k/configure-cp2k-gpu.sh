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
ROOT=$(cd "${HERE}/.." && pwd -P)
DEST=${ROOT}/cp2k/${ARCH}/${PRFX}-gpu
BUILD=build-${ARCH}-${PRFX}-gpu

if [ ! -e "${HERE}/src/cp2k_info.F" ] || [ "${HERE}" != "$(pwd -P)" ]; then
  echo "Error: XCONFIGURE scripts must be located and executed in the application folder!"
  exit 1
fi

# NVPL=1 takes FFTW's interface from NVPL
if [ "1" != "${NVPL}" ]; then FFTWDEP=fftw; fi
# sibling folder (architecture and flavor first), $<NAME>ROOT, or $HOME
for DEP in dbcsr ${FFTWDEP} libint libxc libwignernj libvori libxs libxsmm libxstream; do
  VAR=$(tr "[:lower:]" "[:upper:]" <<<"${DEP}")ROOT
  for DIR in "${ROOT}/${DEP}/${ARCH}/${PRFX}-gpu" "${ROOT}/${DEP}/${ARCH}/${PRFX}-gpu-shared" \
             "${ROOT}/${DEP}/${ARCH}/${PRFX}" "${ROOT}/${DEP}/${ARCH}" \
             "${ROOT}/${DEP}/${PRFX}-gpu" "${ROOT}/${DEP}/${PRFX}-gpu-shared" "${ROOT}/${DEP}/${PRFX}" "${ROOT}/${DEP}" "${!VAR}" \
             "${HOME}/${DEP}/${ARCH}/${PRFX}-gpu" "${HOME}/${DEP}/${ARCH}/${PRFX}-gpu-shared" \
             "${HOME}/${DEP}/${ARCH}/${PRFX}" "${HOME}/${DEP}/${ARCH}" \
             "${HOME}/${DEP}/${PRFX}-gpu" "${HOME}/${DEP}/${PRFX}-gpu-shared" "${HOME}/${DEP}/${PRFX}" "${HOME}/${DEP}";
  do
    if [ "${DIR}" ] && [ "$(ls -d "${DIR}"/lib*/cmake "${DIR}"/lib*/pkgconfig "${DIR}"/lib*/"${DEP}".* 2>/dev/null)" ]; then
      for SUB in "${ARCH}" "$(uname -m)" ""; do  # lib/<target> of a GNU Make build
        if [ ! "${SUB}" ] || [ -e "${DIR}/lib/${SUB}/cmake/${DEP}/${DEP}Config.cmake" ]; then break; fi
      done
      echo "Found ${DEP}: ${DIR}${SUB:+/lib/${SUB}}"
      PREFIXES="${PREFIXES:+${PREFIXES};}${DIR}"
      if [ "${SUB}" ]; then CONFOPTS+=" -D${DEP}_DIR=${DIR}/lib/${SUB}/cmake/${DEP}"; fi
      case "${DEP}" in
        dbcsr) DBCSR=${DIR} ;;
        libint) CONFOPTS+=" -DCP2K_USE_LIBINT2=ON" ;;
        libxc) CONFOPTS+=" -DCP2K_USE_LIBXC=ON" ;;
        libvori) CONFOPTS+=" -DCP2K_USE_VORI=ON" ;;
        libxs) CONFOPTS+=" -DCP2K_USE_LIBXS=ON" ;;
        libxsmm) CONFOPTS+=" -DCP2K_USE_LIBXSMM=ON" ;;
        fftw) FFTW=${DIR} ;;
      esac
      break
    fi
  done
done

if [ ! "${DBCSR}" ]; then  # required by CP2K, but CMAKE_PREFIX_PATH may provide it
  # shellcheck disable=SC2012
  BLD=$(ls -d "${ROOT}/dbcsr/build-${ARCH}-${PRFX}-gpu"* 2>/dev/null | head -n1)
  if [ "${BLD}" ]; then
    echo "Warning: DBCSR not installed, run: cmake --build ${BLD} --target install"
  else
    echo "Warning: DBCSR not found, see configure-dbcsr-gpu.sh (installs into ${ROOT}/dbcsr/${ARCH}/${PRFX}-gpu)"
  fi
fi

# NVPL (e.g., Grace) provides FFTW's interface, NVPL=1 also selects its BLAS/LAPACK/ScaLAPACK
for DIR in ${NVPL_ROOT:+"${NVPL_ROOT}"} /usr; do
  # shellcheck disable=SC2012
  NVPLLIB=$(ls -d "${DIR}"/lib*/libnvpl_fftw.so "${DIR}"/lib/*/libnvpl_fftw.so 2>/dev/null | head -n1)
  if [ "${NVPLLIB}" ]; then NVPLLIB=$(dirname "${NVPLLIB}"); NVPLINC=${DIR}/include; break; fi
done
if [ "1" = "${NVPL}" ] && [ ! "${NVPLLIB}" ]; then
  echo "Error: NVPL requested but not found (NVPL_ROOT)!"
  exit 1
fi
# CP2K prefers FFTW found by pkg-config, which cannot be overridden
if [ "${NVPLLIB}" ] && [ ! "${FFTW}" ] && pkg-config --exists fftw3 2>/dev/null; then
  echo "Found fftw: $(pkg-config --variable=prefix fftw3) (pkg-config, NVPL's FFT not used)"
  NVPLFFT=0
fi
if [ "${NVPLLIB}" ] && [ ! "${FFTW}" ] && [ "0" != "${NVPLFFT}" ]; then
  echo "Found NVPL: ${NVPLLIB}"
  CONFOPTS+=" -DCP2K_FFTW3_FOUND=ON -DCP2K_FFTW3_INCLUDE_DIRS=${NVPLINC}/nvpl_fftw"
  CONFOPTS+=" -DCP2K_FFTW3_LINK_LIBRARIES=${NVPLLIB}/libnvpl_fftw.so"
  CONFOPTS+=" -DCP2K_FFTW3_OMP_FOUND=ON -DCP2K_FFTW3_OMP_LINK_LIBRARIES=${NVPLLIB}/libnvpl_fftw.so"
fi
if [ "1" = "${NVPL}" ]; then  # DBCSR must use the same BLAS/LAPACK
  CONFOPTS+=" -DCP2K_BLAS_VENDOR=CUSTOM -DCP2K_BLAS_INCLUDE_DIRS=${NVPLINC}"
  CONFOPTS+=" -DCP2K_BLAS_LINK_LIBRARIES=${NVPLLIB}/libnvpl_blas_lp64_gomp.so;${NVPLLIB}/libnvpl_blas_core.so"
  CONFOPTS+=" -DCP2K_LAPACK_LINK_LIBRARIES=${NVPLLIB}/libnvpl_lapack_lp64_gomp.so;${NVPLLIB}/libnvpl_lapack_core.so"
  CONFOPTS+=" -DCP2K_SCALAPACK_VENDOR=NVPL"
  if [ "${NVPL_ROOT}" ]; then PREFIXES="${PREFIXES:+${PREFIXES};}${NVPL_ROOT}"; fi
fi

# CP2K sets its own optimization level per build type
# shellcheck disable=SC2086
cmake -S "${HERE}" -B "${BUILD}" \
  -DCMAKE_INSTALL_PREFIX="${DEST}" -DCMAKE_INSTALL_LIBDIR=lib \
  -DCMAKE_INSTALL_RPATH="${DEST}/lib" -DCMAKE_INSTALL_RPATH_USE_LINK_PATH=ON \
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_PREFIX_PATH="${PREFIXES}" \
  -DCMAKE_C_COMPILER=mpicc -DCMAKE_C_FLAGS="${TARGET}" \
  -DCMAKE_CXX_COMPILER=mpicxx -DCMAKE_CXX_FLAGS="${TARGET}" \
  -DCMAKE_Fortran_COMPILER=mpif90 -DCMAKE_Fortran_FLAGS="${TARGET}" \
  -DCP2K_USE_MPI=ON -DCP2K_USE_ACCEL=OPENCL ${CONFOPTS} \
  "$@" && \
echo "Next: cmake --build ${BUILD} -j $(nproc)" && \
echo "  or: cmake --build ${BUILD} --target install -j $(nproc)  # installs into ${DEST}"
