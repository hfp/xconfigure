# XCONFIGURE

XCONFIGURE is a collection of configure wrapper scripts for various HPC applications. The purpose of the scripts is to configure the application in question with optimized flags for the system running the script, primarily using the GNU Compiler Collection (`configure-<name>.sh`) and alternatively the Intel Compiler (`configure-<name>-icx.sh`). XCONFIGURE helps to rely on a "build recipe", which is known to expose the highest performance or to reliably complete the build process.

> [Contributions](CONTRIBUTING.md#contributing) are very welcome!

Each application (or library) is hosted in a separate directory. To configure (and ultimately build) an application, one can rely on a single script which then downloads a specific wrapper into the current working directory (of the desired application).

```bash
wget --no-check-certificate https://github.com/hfp/xconfigure/raw/main/configure-get.sh
chmod +x configure-get.sh

echo "EXAMPLE: recipe for LIBXC"
./configure-get.sh libxc
```

The scripts generate code for the system running the script (`-march=native`, `-mcpu=native` on Arm, or `-xHost`). Libraries are installed next to the source code using `<name>/<arch>/<tagname>` (e.g., `libint/sapphirerapids/gnu`), and CMake-based builds use `build-<arch>-<tagname>` inside of the source folder. The `<arch>` is determined by the compiler (e.g., `sapphirerapids` or `neoverse-v2`), which allows to share one folder structure (NFS) among different systems, and `XCFG_ARCH` overrides the name. To generate code for a target other than the system running the script, `XCFG_TARGET` names it as the compiler does (e.g., `XCFG_TARGET=x86-64-v3` for binaries shared among different x86-64 systems or built into a container image); the installation and build folders are named accordingly.

On systems without access to the Internet, one can [download](https://github.com/hfp/xconfigure/archive/master.zip) (or clone) the entire collection upfront. To configure an application, please open the [config](https://github.com/hfp/xconfigure/tree/master/config) folder directly or use the [documentation](https://xconfigure.readthedocs.io/) and then follow the build recipe of the desired application or library.

## Documentation

* [**ReadtheDocs**](https://xconfigure.readthedocs.io/): online documentation with full text search: [CP2K](https://github.com/hfp/xconfigure/tree/master/config/cp2k), [ELPA](https://github.com/hfp/xconfigure/tree/master/config/elpa), [LIBINT](https://github.com/hfp/xconfigure/tree/master/config/libint), [LIBXC](https://github.com/hfp/xconfigure/tree/master/config/libxc), [LIBWIGNERNJ](https://github.com/hfp/xconfigure/tree/master/config/libwignernj), [LIBVORI](https://github.com/hfp/xconfigure/tree/master/config/libvori), [FFTW](https://github.com/hfp/xconfigure/tree/master/config/fftw), [DBCSR](https://github.com/hfp/xconfigure/tree/master/config/dbcsr), and [LIBXSMM](https://github.com/hfp/xconfigure/tree/master/config/libxsmm).
* [**PDF**](https://github.com/hfp/xconfigure/raw/main/xconfigure.pdf): a single documentation file.

## Related Projects

* Spack Package Manager: [http://computation.llnl.gov/projects/spack-hpc-package-manager](http://computation.llnl.gov/projects/spack-hpc-package-manager)
* EasyBuild / EasyConfig (University of Gent): [https://github.com/easybuilders](https://github.com/easybuilders)

Please note that XCONFIGURE has a narrower scope when compared to the above package managers.
