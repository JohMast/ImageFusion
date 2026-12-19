test_that("starfm() returns SpatRasters equal to the file-based results", {
  p <- starfm(terra::rast(landsat[1]), lapply(modis[1:10], terra::rast),
              high_dates = 68, low_dates = 68:77, pred_dates = c(73, 77))
  expect_named(p, c("73", "77"))
  expect_s4_class(p[["73"]], "SpatRaster")
  expect_raster_equal(p[["73"]], reference("starfm_0.0.3_p73.tif"))
})

test_that("estarfm() and fitfc() accept file names", {
  p <- estarfm(landsat[1:2], modis[1:10], c(68, 77), 68:77, 72)
  expect_raster_equal(p[["72"]], reference("estarfm_0.0.3_p72.tif"))
  p <- fitfc(landsat[1], modis[1:10], 68, 68:77, 73)
  expect_raster_equal(p[["73"]], reference("fitfc_0.0.3_p73.tif"))
})

test_that("fitfc() with two pairs predicts once from each pair", {
  p <- fitfc(landsat[1:2], modis[1:10], c(68, 77), 68:77, 72)
  expect_named(p, c("72_from_pair_68", "72_from_pair_77"))
})

test_that("masks are applied and can be returned", {
  m <- terra::rast(landsat[1])[[1]] > 0
  m[1:10, 1:12] <- 0
  p <- starfm(landsat[1], modis[1:10], 68, 68:77, 74, mask = m, output_masks = TRUE)
  expect_named(p, c("predictions", "masks"))
  mv <- terra::values(p$masks[[1]])
  expect_false(anyNA(mv))
  expect_equal(sum(mv[, 1] == 0), 120)
  # same result as the file-based function with the same mask file
  # (masked locations are not predicted, so only compare the unmasked ones)
  mask_file <- tempfile(fileext = ".tif")
  terra::writeRaster(terra::ifel(m == 0, 0, 255), mask_file, datatype = "INT1U", NAflag = NA)
  out <- tempfile(fileext = ".tif")
  quietly(starfm_job(input_filenames = c(landsat[1], modis[1:10]),
                     input_resolutions = c("high", rep("low", 10)),
                     input_dates = c(68, 68:77), pred_dates = 74, pred_filenames = out,
                     MASKIMG_options = paste0("--mask-img=", mask_file), verbose = FALSE))
  keep <- terra::values(m)[, 1] == 1
  expect_equal(unname(terra::values(p$predictions[[1]])[keep, ]),
               unname(terra::values(terra::rast(out))[keep, ]))
})

test_that("predictions with pred_area cover exactly that area, on all platforms", {
  # with OpenMP the C++ code returns a full size image, without OpenMP only the area
  tmpl <- terra::rast(landsat[1])
  window <- terra::ext(terra::xmin(tmpl) + 3 * terra::res(tmpl)[1], terra::xmin(tmpl) + 33 * terra::res(tmpl)[1],
                       terra::ymax(tmpl) - 29 * terra::res(tmpl)[2], terra::ymax(tmpl) - 4 * terra::res(tmpl)[2])
  for (alg in list(starfm, estarfm)) {
    p <- alg(landsat[1:2], modis[1:10], c(68, 77), 68:77, 71, pred_area = c(3, 4, 30, 25))
    expect_equal(dim(p[[1]])[1:2], c(25, 30))
    expect_equal(as.vector(terra::ext(p[[1]])), as.vector(window), tolerance = 1e-9)
    expect_true(terra::same.crs(p[[1]], tmpl))
    expect_false(anyNA(terra::values(p[[1]])))
  }
})

test_that("in-memory SpatRasters work", {
  mem <- function(f) { r <- terra::rast(f); r2 <- terra::rast(r); terra::values(r2) <- terra::values(r); r2 }
  h <- mem(landsat[1])
  expect_true(all(terra::inMemory(h)))
  p <- starfm(h, lapply(modis[1:10], mem), 68, 68:77, 73)
  # processed as 64 bit floats instead of 32 bit floats: tiny differences only
  expect_raster_equal(p[["73"]], reference("starfm_0.0.3_p73.tif"), tolerance = 1e-5)
})

test_that("imginterp() fills gaps like imginterp_task()", {
  i <- imginterp(lapply(landsat_gaps, terra::rast), c(68, 77, 93, 100), limit_days = 15,
                 invalid_ranges = "[-inf,-1]")
  expect_named(i, c("68", "77", "93", "100"))
  expect_raster_equal(i[["77"]], reference("imginterp_0.0.3_77.tif"))
  i <- imginterp(landsat_gaps, c(68, 77, 93, 100), limit_days = 30, output_pixelstate = TRUE)
  expect_named(i, c("interpolated", "pixelstate"))
  expect_true(all(terra::values(i$pixelstate[[1]]) %in% c(0, 64, 128, 192)))
})

test_that("clear errors for bad input", {
  expect_error(starfm("does_not_exist.tif", modis[1:2], 68, 68:69, 69), "does not exist")
  expect_error(starfm(landsat[1], modis[1:2], c(68, 77), 68:69, 69), "same length")
  expect_error(starfm(landsat[1], modis[1:2], 68, 68:69, 75), "low resolution image")
})

test_that("the registry is empty after errors", {
  expect_error(starfm(landsat[1], modis[1:2], 68, 68:69, 69, MASKRANGE_options = "--no-such-option"))
  p <- starfm(landsat[1], modis[1:10], 68, 68:77, 73)
  expect_raster_equal(p[["73"]], reference("starfm_0.0.3_p73.tif"))
  expect_length(ImageFusion:::.if_env$mem, 0)
})

test_that("Windows paths lose no backslashes on their way to the C++ option parser", {
  expect_equal(ImageFusion:::.if_slashes("C:\\Users\\me\\AppData\\file.tif"), "C:/Users/me/AppData/file.tif")
  expect_null(ImageFusion:::.if_slashes(NULL))
  # the mask file name is passed in an option string
  expect_false(grepl("\\", ImageFusion:::.if_mask_file(terra::rast(landsat[1])[[1]] > 0), fixed = TRUE))
})
