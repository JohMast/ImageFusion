# ImageFusion 0.1.0

## No more GDAL dependency

* The C++ code no longer reads or writes files with GDAL. Rasters are read and written in R
  with 'terra' and passed to the C++ code in memory. The only system requirement left is
  OpenCV (core and imgproc), which is available on CRAN's build machines and through the
  usual package managers (`libopencv-dev`, `opencv-devel`, `brew install opencv`).
* On macOS, OpenCV is found with pkg-config, in Homebrew or in CRAN's macOS libraries
  (/opt/R/arm64, /opt/R/x86_64); nothing is downloaded during installation.
* The build no longer bundles GDAL, PROJ and their dependencies on Windows (previously about
  60 MB of compiled code), and the rgdal-derived `configure.ac` is gone.
* 'raster' was replaced by 'terra'.
* The unused SPSTFM and STAARCH sources were removed.

## New SpatRaster interface

* `starfm()`, `estarfm()`, `fitfc()` and `imginterp()` take and return 'terra' SpatRaster
  objects (or file names) and write nothing to disk. They accept the same options as the
  `*_job()` and `imginterp_task()` functions.

## Unchanged

* `starfm_job()`, `estarfm_job()`, `fitfc_job()`, `imginterp_task()` and `imagefusion_task()`
  keep their arguments and write the same files. Their results were checked against version
  0.0.3 (tests in `tests/testthat/test-reference.R`).

## Bug fixes

* Predictions with `pred_area` now cover exactly the prediction area, with the correct
  georeference, on all platforms. In 0.0.3, builds with OpenMP (usually Windows and Linux)
  returned a full-size image with undefined values outside the prediction area and a
  georeference shifted by the offset of the area; builds without OpenMP (usually macOS)
  returned the area only.

* `imginterp_task()`: if `out_prefix` is an existing folder without a trailing slash, the
  output files are now written into that folder instead of next to it.
* On Windows, backslashes in file names given to `imginterp_task()` and in `MASKIMG_options`
  are converted to forward slashes. The C++ option parser treated them as escape characters
  and dropped them.

## Known issues (also in 0.0.3)

* Masked locations are not written by the algorithms and contain undefined values. Use
  `output_masks` to identify them.
* `fitfc_job()` with value range masks (`MASKRANGE_options`) can give different results from
  run to run, also for valid locations: the residuals of masked locations are not initialised
  before they are used by the spatial filtering and residual compensation steps.
* `imginterp_task()` ignores `layers`, `ql_layers`, `ql_bits`, `mask_layers` and `mask_bits`,
  and uses the values of `out_prefix` / `out_postfix` for `out_pixelstate_prefix` /
  `out_pixelstate_postfix`.

# ImageFusion 0.0.3

C++ support for clang was fixed. Filesystem functions changed from std::filesystem to GDAL.
As a result, portability, particularly for macOS, is improved.
