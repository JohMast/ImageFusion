landsat <- list.files(system.file("landsat/filled", package = "ImageFusion"), "\\.tif$", full.names = TRUE)
landsat_gaps <- list.files(system.file("landsat/unfilled", package = "ImageFusion"), "\\.tif$", full.names = TRUE)
modis <- list.files(system.file("modis", package = "ImageFusion"), "\\.tif$", recursive = TRUE, full.names = TRUE)

reference <- function(f) terra::rast(test_path("reference", f))

# geometry identical, values equal up to floating point differences between compilers / platforms
expect_raster_equal <- function(a, b, tolerance = 1e-6) {
  expect_equal(dim(a), dim(b))
  expect_equal(as.vector(terra::ext(a)), as.vector(terra::ext(b)), tolerance = 1e-9)
  expect_true(terra::same.crs(a, b))
  va <- unname(terra::values(a)); vb <- unname(terra::values(b))
  expect_identical(is.na(va), is.na(vb))
  expect_equal(va, vb, tolerance = tolerance)
}

quietly <- function(expr) {
  utils::capture.output(res <- expr)
  invisible(res)
}
