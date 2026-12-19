## Submission

This is a new submission of ImageFusion (the 0.0.3 submission in 2021 was not completed, as portability to macos could not be ensured).

Version 0.1.0 removes the GDAL and PROJ dependencies of the compiled code, which caused the
portability problems and the large installed size (61 MB) of the earlier submission. The Raster
files are now read and written in R with the terra package amd the C++ code receives images in memory. The
only system requirement is now  OpenCV (core and imgproc), found with pkg-config. On Windows the
OpenCV of Rtools is used (build files adapted from the 'opencv' package).

## Test environments
* local Windows R 4.5.0.
* local Ubuntu 24.04, R 4.3.3, OpenCV 4.6
* GitHub Actions: windows-latest, macos-latest (release), ubuntu-latest (devel, release & oldrel-1)

## R CMD check results

0 errors | 0 warnings | notes:

* installed size: the shared library contains debug symbols on Linux (2.6 MB stripped).
