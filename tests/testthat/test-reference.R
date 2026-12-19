# The reference rasters were produced with ImageFusion 0.0.3, the last version that read and
# wrote files with GDAL directly. Same inputs and options must give the same results.

test_that("starfm_job reproduces ImageFusion 0.0.3", {
  out <- tempfile(fileext = ".tif")
  quietly(starfm_job(input_filenames = c(landsat[1], modis[1:10]),
                     input_resolutions = c("high", rep("low", 10)),
                     input_dates = c(68, 68:77), pred_dates = 73,
                     pred_filenames = out, verbose = FALSE))
  expect_raster_equal(terra::rast(out), reference("starfm_0.0.3_p73.tif"))
})

test_that("estarfm_job reproduces ImageFusion 0.0.3", {
  out <- tempfile(fileext = ".tif")
  quietly(estarfm_job(input_filenames = c(landsat[1:2], modis[1:10]),
                      input_resolutions = c("high", "high", rep("low", 10)),
                      input_dates = c(68, 77, 68:77), pred_dates = 72, date1 = 68, date3 = 77,
                      pred_filenames = out, verbose = FALSE))
  expect_raster_equal(terra::rast(out), reference("estarfm_0.0.3_p72.tif"))
})

test_that("fitfc_job reproduces ImageFusion 0.0.3", {
  out <- tempfile(fileext = ".tif")
  quietly(fitfc_job(input_filenames = c(landsat[1], modis[1:10]),
                    input_resolutions = c("high", rep("low", 10)),
                    input_dates = c(68, 68:77), pred_dates = 73,
                    pred_filenames = out, verbose = FALSE))
  expect_raster_equal(terra::rast(out), reference("fitfc_0.0.3_p73.tif"))
})

test_that("imginterp_task reproduces ImageFusion 0.0.3", {
  out_dir <- tempfile()
  dir.create(out_dir)
  # an existing folder as prefix: the files go into it (a "/" is added if missing)
  quietly(imginterp_task(filenames = landsat_gaps, dates = c(68, 77, 93, 100), limit_days = 15,
                         invalid_ranges = "[-inf,-1]", out_prefix = out_dir))
  out <- file.path(out_dir, basename(landsat_gaps[2]))
  expect_true(file.exists(out))
  expect_raster_equal(terra::rast(out), reference("imginterp_0.0.3_77.tif"))
  # the gaps were filled
  expect_gt(sum(is.na(terra::values(terra::rast(landsat_gaps[2])))),
            sum(is.na(terra::values(terra::rast(out)))))
})
