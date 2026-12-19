#' Image fusion with SpatRaster objects
#'
#' @description Fuse high resolution images (e.g. Landsat) and low resolution images (e.g.
#' MODIS) to predict high resolution images for the dates of the low resolution images.
#' These functions take and return \link[terra:SpatRaster-class]{SpatRaster} objects; nothing
#' is written to disk. They use the same C++ implementations and accept the same options as
#' \code{\link{starfm_job}}, \code{\link{estarfm_job}} and \code{\link{fitfc_job}}.
#'
#' \itemize{
#'   \item \code{starfm}: STARFM (Gao et al. 2006). Single pair or double pair mode.
#'   \item \code{estarfm}: ESTARFM (Zhu et al. 2010). Requires two pairs.
#'   \item \code{fitfc}: Fit-FC (Wang and Atkinson 2018). With two pairs, predictions between the
#'   pair dates are done twice, once from each pair.
#' }
#'
#' @param high High resolution images: a SpatRaster (one date) or a list of SpatRasters or file
#'   names, one per date. Multiple layers are fused band by band.
#' @param low Low resolution images, resampled to the grid of the high resolution images: a
#'   SpatRaster or a list of SpatRasters or file names, one per date.
#' @param high_dates,low_dates Numeric dates (e.g. day of year) of \code{high} and \code{low}.
#' @param pred_dates Numeric dates to predict. There must be a low resolution image for each.
#' @param mask (Optional) A single layer SpatRaster (or one layer per band) on the high
#'   resolution grid. Locations that are \code{0}, \code{FALSE} or \code{NA} are excluded from the
#'   fusion. Combined with the value range options (\code{MASKRANGE_options}).
#' @param output_masks Also return the mask used for each prediction? Default \code{FALSE}.
#' @param verbose Print progress? Default \code{FALSE}.
#' @param ... Further options of \code{\link{starfm_job}}, \code{\link{estarfm_job}} or
#'   \code{\link{fitfc_job}}, such as \code{pred_area}, \code{winsize}, \code{date1},
#'   \code{date3}, \code{n_cores}, \code{MASKRANGE_options} or \code{use_nodata_value}.
#'
#' @return A named list of SpatRasters, one per predicted date (names are the dates; for
#'   \code{fitfc} with two pairs, \code{"<date>_from_pair_<pair date>"}). If
#'   \code{output_masks = TRUE}, a list with elements \code{predictions} and \code{masks}.
#'   Masked locations could not be predicted and contain undefined
#'   values; use \code{output_masks} to identify them. With \code{pred_area}, predictions cover
#'   only that area.
#'
#' @references Gao, F., Masek, J., Schwaller, M., & Hall, F. (2006). On the blending of the
#'   Landsat and MODIS surface reflectance: Predicting daily Landsat surface reflectance. IEEE
#'   Transactions on Geoscience and Remote Sensing, 44(8), 2207-2218.
#'
#'   Zhu, X., Chen, J., Gao, F., Chen, X., & Masek, J. G. (2010). An enhanced spatial and
#'   temporal adaptive reflectance fusion model for complex heterogeneous regions. Remote Sensing
#'   of Environment, 114(11), 2610-2623.
#'
#'   Wang, Q., & Atkinson, P. M. (2018). Spatio-temporal fusion for daily Sentinel-2 images.
#'   Remote Sensing of Environment, 204, 31-42.
#'
#' @examples
#' library(ImageFusion)
#' library(terra)
#' landsat <- list.files(system.file("landsat/filled", package = "ImageFusion"),
#'                       ".tif$", full.names = TRUE)
#' modis <- list.files(system.file("modis", package = "ImageFusion"),
#'                     ".tif$", recursive = TRUE, full.names = TRUE)
#'
#' # Predict days 73 and 77 from the image pair of day 68
#' pred <- starfm(high = rast(landsat[1]), low = lapply(modis[1:10], rast),
#'                high_dates = 68, low_dates = 68:77, pred_dates = c(73, 77))
#' pred[["73"]]
#'
#' # Two pairs (days 68 and 77), predict in between
#' pred2 <- estarfm(high = landsat[1:2], low = modis[1:10],
#'                  high_dates = c(68, 77), low_dates = 68:77, pred_dates = 72)
#' @name fusion
NULL

#' @rdname fusion
#' @export
starfm <- function(high, low, high_dates, low_dates, pred_dates, mask = NULL,
                   output_masks = FALSE, verbose = FALSE, ...) {
  .if_fusion(starfm_job, high, low, high_dates, low_dates, pred_dates, mask, output_masks, verbose, ...)
}

#' @rdname fusion
#' @export
estarfm <- function(high, low, high_dates, low_dates, pred_dates, mask = NULL,
                    output_masks = FALSE, verbose = FALSE, ...) {
  .if_fusion(estarfm_job, high, low, high_dates, low_dates, pred_dates, mask, output_masks, verbose, ...)
}

#' @rdname fusion
#' @export
fitfc <- function(high, low, high_dates, low_dates, pred_dates, mask = NULL,
                  output_masks = FALSE, verbose = FALSE, ...) {
  .if_fusion(fitfc_job, high, low, high_dates, low_dates, pred_dates, mask, output_masks, verbose, ...)
}


# Evaluate expr; unless verbose, drop what the C++ code prints to the console
.if_quietly <- function(expr, verbose) {
  if (verbose) return(expr)
  res <- NULL
  utils::capture.output(res <- expr)
  res
}

.if_as_list <- function(x) {
  if (inherits(x, "SpatRaster")) return(list(x))
  if (is.character(x)) return(as.list(x))
  if (is.list(x)) return(x)
  stop("Expected a SpatRaster, a list of SpatRasters or file names.", call. = FALSE)
}

# Convert a mask to a temporary 8 bit file with 0 (invalid) and 255 (valid), as the C++ code
# expects. Returns the file name.
.if_mask_file <- function(mask) {
  if (is.character(mask)) mask <- terra::rast(mask)
  if (!inherits(mask, "SpatRaster")) stop("'mask' must be a SpatRaster or a file name.", call. = FALSE)
  m <- terra::ifel(is.na(mask) | mask == 0, 0, 255)
  f <- tempfile("ImageFusion_mask_", fileext = ".tif")
  terra::writeRaster(m, f, datatype = "INT1U", NAflag = NA, overwrite = TRUE)
  .if_slashes(f)  # goes into an option string (--mask-img=...)
}

.if_fusion <- function(job, high, low, high_dates, low_dates, pred_dates, mask, output_masks, verbose, ...) {
  high <- .if_as_list(high)
  low <- .if_as_list(low)
  if (length(high) != length(high_dates))
    stop("'high' and 'high_dates' must have the same length.", call. = FALSE)
  if (length(low) != length(low_dates))
    stop("'low' and 'low_dates' must have the same length.", call. = FALSE)
  if (!all(pred_dates %in% low_dates))
    stop("There must be a low resolution image for every date in 'pred_dates'.", call. = FALSE)

  hk <- .if_register(high, "high")
  lk <- .if_register(low, "low")
  on.exit(.if_unregister(c(hk, lk)), add = TRUE)

  args <- list(...)
  if (!is.null(mask)) {
    mf <- .if_mask_file(mask)
    on.exit(unlink(mf), add = TRUE)
    args$MASKIMG_options <- trimws(paste(if (is.null(args$MASKIMG_options)) "" else args$MASKIMG_options,
                                         paste0("--mask-img=", mf)))
  }
  if (is.null(args$pred_area)) {
    tmpl <- .if_rast(hk[1])
    args$pred_area <- c(0, 0, terra::ncol(tmpl), terra::nrow(tmpl))
  }
  args$pred_area <- as.numeric(args$pred_area)

  .if_env$counter <- .if_env$counter + 1L
  pred_keys <- sprintf("ImageFusion_pred_%d_%s.tif", .if_env$counter, pred_dates)

  run <- function() .if_collect(do.call(job, c(list(
    input_filenames = c(hk, lk),
    input_resolutions = c(rep("high", length(hk)), rep("low", length(lk))),
    input_dates = as.numeric(c(high_dates, low_dates)),
    pred_dates = as.numeric(pred_dates),
    pred_filenames = pred_keys,
    output_masks = output_masks,
    verbose = verbose), args)))
  res <- .if_quietly(run(), verbose)

  # map file names back to dates
  stems <- sub("\\.tif$", "", pred_keys)
  preds <- list()
  for (i in seq_along(pred_keys)) {
    if (!is.null(res[[pred_keys[i]]])) {
      preds[[as.character(pred_dates[i])]] <- res[[pred_keys[i]]]
    }
    # fitfc with two pairs: <stem>_from_pair_<date>.tif
    pair_names <- grep(paste0("^", stems[i], "_from_pair_[0-9.]+\\.tif$"), names(res), value = TRUE)
    for (nm in pair_names) {
      preds[[paste0(pred_dates[i], sub("\\.tif$", "", sub(stems[i], "", nm, fixed = TRUE)))]] <- res[[nm]]
    }
  }
  if (!output_masks) return(preds)

  mask_names <- grep("MaskImage", names(res), value = TRUE)
  masks <- list()
  for (nm in mask_names) {
    # <pred file name><pred date>_from_<date1>[_and_<date3>]MaskImage.tif
    for (i in seq_along(pred_keys)) {
      if (startsWith(nm, pred_keys[i]) || startsWith(nm, stems[i])) {
        lab <- sub("MaskImage\\.tif$", "", substring(nm, nchar(pred_keys[i]) + 1))
        masks[[lab]] <- res[[nm]]
      }
    }
  }
  list(predictions = preds, masks = masks)
}


#' Interpolate gaps in an image time series (SpatRaster interface)
#'
#' @description Fill invalid or cloudy locations in a time series of images by linear
#' interpolation in time, using the same C++ implementation and options as
#' \code{\link{imginterp_task}}, but with SpatRaster objects instead of files.
#'
#' @param x A list of SpatRasters (or file names), one per date, all with the same geometry.
#' @param dates Numeric dates of \code{x}.
#' @param limit_days Maximum number of days to look forward and backward for valid values.
#' @param output_pixelstate Also return the pixel state for each image? Default \code{FALSE}.
#' @param ... Further options of \code{\link{imginterp_task}}, such as \code{interp_ranges},
#'   \code{valid_ranges}, \code{invalid_ranges}, \code{use_nodata}, \code{interp_invalid} or
#'   \code{ql_filenames}.
#'
#' @return A named list (names are the dates) of interpolated SpatRasters. If
#'   \code{output_pixelstate = TRUE}, a list with elements \code{interpolated} and
#'   \code{pixelstate}. Pixel states are 0 (nodata), 1 (not interpolated), 2 (interpolated) or
#'   3 (clear).
#'
#' @examples
#' library(ImageFusion)
#' library(terra)
#' landsat_with_gaps <- list.files(system.file("landsat/unfilled", package = "ImageFusion"),
#'                                 ".tif$", full.names = TRUE)
#' filled <- imginterp(lapply(landsat_with_gaps, rast), dates = c(68, 77, 93, 100),
#'                     limit_days = 15, invalid_ranges = "[-inf,-1]")
#' # NAs before and after the interpolation
#' sum(is.na(values(rast(landsat_with_gaps[2]))))
#' sum(is.na(values(filled[["77"]])))
#' @export
imginterp <- function(x, dates, limit_days = 5, output_pixelstate = FALSE, ...) {
  x <- .if_as_list(x)
  if (length(x) != length(dates)) stop("'x' and 'dates' must have the same length.", call. = FALSE)
  args <- list(...)
  for (a in c("filenames", "out_prefix", "out_postfix", "out_pixelstate_prefix", "out_pixelstate_postfix")) {
    if (!is.null(args[[a]])) stop("Argument '", a, "' is not used by imginterp(); see imginterp_task().", call. = FALSE)
  }
  keys <- .if_register(x, "series")
  on.exit(.if_unregister(keys), add = TRUE)

  verbose <- isTRUE(args$verbose)
  res <- .if_quietly(.if_collect(do.call(imginterp_task, c(list(
    filenames = keys, dates = dates, limit_days = limit_days,
    output_pixelstate = output_pixelstate, out_prefix = "interp_"), args))), verbose)

  stems <- sub("\\.tif$", "", keys)
  interp <- list(); ps <- list()
  for (i in seq_along(keys)) {
    o <- res[[paste0("interp_", stems[i], ".tif")]]
    if (!is.null(o)) interp[[as.character(dates[i])]] <- o
    p <- res[[paste0("ps_interp_", stems[i], ".tif")]]
    if (!is.null(p)) ps[[as.character(dates[i])]] <- p
  }
  if (output_pixelstate) list(interpolated = interp, pixelstate = ps) else interp
}
