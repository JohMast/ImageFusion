# Raster input and output with terra.
#
# The C++ code (imagefusion library) refers to images by name. It does not open files
# itself; instead it calls back into R:
#   .if_info_for_cpp(key)  size, number of layers, data type and nodata value (no pixel values)
#   .if_load_for_cpp(key)  pixel values as an array (rows, cols, layers)
# A key is either a file name or the key of a SpatRaster registered with .if_register().
# Images the C++ code "writes" are returned to R as a list and handled by .if_handle_outputs():
# written to the requested files with terra, or collected as SpatRaster objects.

.if_env <- new.env(parent = emptyenv())
.if_env$mem <- list()        # key -> SpatRaster, for the SpatRaster interface
.if_env$collect <- FALSE     # TRUE: collect outputs instead of writing files
.if_env$results <- list()    # collected outputs (file name -> SpatRaster)
.if_env$counter <- 0L        # for unique keys (does not touch the random number stream)

# terra data type codes <-> imagefusion base types
.if_types <- c(INT1U = "uint8", INT1S = "int8", INT2U = "uint16", INT2S = "int16",
               INT4S = "int32", FLT4S = "float32", FLT8S = "float64")

# File names that go into option strings for the C++ code must not contain backslashes: the
# option parser treats them as escape characters (so C:\Users becomes C:Users). Windows also
# accepts forward slashes.
.if_slashes <- function(x) {
  if (is.null(x)) return(x)
  gsub("\\", "/", x, fixed = TRUE)
}

.if_rast <- function(key) {
  if (inherits(key, "SpatRaster")) return(key)
  r <- .if_env$mem[[key]]
  if (!is.null(r)) return(r)
  if (!file.exists(key)) stop("File does not exist: ", key, call. = FALSE)
  terra::rast(key)
}

# terra data type code of the first layer, as it is passed to C++.
# In-memory rasters have no file data type; their values are passed as 64 bit floats.
.if_datatype <- function(r) {
  dt <- if (all(terra::inMemory(r))) "" else terra::datatype(r)[1]
  if (is.na(dt) || !nzchar(dt)) return("FLT8S")
  if (dt == "INT4U") {
    warning("Unsigned 32 bit integer images are not supported by the C++ library; ",
            "they are processed as 64 bit floating point images.", call. = FALSE)
    return("FLT8S")
  }
  if (!dt %in% names(.if_types)) return("FLT8S")
  dt
}

# Nodata value of a file-backed raster as stored in the file (first band), NA if none.
# terra turns nodata cells into NA; the C++ code needs the original value back, because it
# masks pixels by comparing against the nodata value (use_nodata_value).
.if_nodata <- function(r) {
  # In-memory rasters have no nodata value. If they contain NA, use -DBL_MAX as nodata value,
  # so that NA cells are masked (use_nodata_value) like nodata cells of files.
  if (all(terra::inMemory(r))) return(if (anyNA(terra::values(r))) -.Machine$double.xmax else NA_real_)
  src <- terra::sources(r)
  src <- src[nzchar(src)]
  if (length(src) == 0) return(NA_real_)
  info <- paste(terra::describe(src[1], options = "-json"), collapse = "\n")
  m <- regmatches(info, regexpr('"noDataValue"\\s*:\\s*[^,\n}]+', info))
  if (length(m) == 0) return(NA_real_)
  val <- trimws(sub('"noDataValue"\\s*:\\s*', "", m))
  val <- gsub('"', "", val)
  nd <- suppressWarnings(as.numeric(val))
  if (is.na(nd)) return(NA_real_)
  # GDAL reports the nodata value of Float32 bands rounded to float precision; the C++ code
  # compares pixel values against that rounded value, so do the same.
  if (.if_datatype(r) == "FLT4S") nd <- .if_as_float32(nd)
  nd
}

.if_as_float32 <- function(x) {
  readBin(writeBin(as.double(x), raw(), size = 4), "double", n = length(x), size = 4)
}

.if_info_for_cpp <- function(key) {
  r <- .if_rast(key)
  list(nrow = terra::nrow(r), ncol = terra::ncol(r), nlyr = terra::nlyr(r),
       type = unname(.if_types[.if_datatype(r)]), nodata = .if_nodata(r))
}

.if_load_for_cpp <- function(key) {
  r <- .if_rast(key)
  v <- terra::as.array(r)
  storage.mode(v) <- "double"
  list(values = v, type = unname(.if_types[.if_datatype(r)]), nodata = .if_nodata(r))
}

# Register SpatRasters (or file names) under generated keys for the duration of a call.
# Returns the keys. The keys end in ".tif", because the C++ code derives output formats from
# file extensions.
.if_register <- function(x, prefix) {
  if (inherits(x, "SpatRaster")) x <- list(x)
  keys <- character(length(x))
  for (i in seq_along(x)) {
    xi <- x[[i]]
    if (is.character(xi)) {
      if (!file.exists(xi)) stop("File does not exist: ", xi, call. = FALSE)
      xi <- terra::rast(xi)
    }
    if (!inherits(xi, "SpatRaster")) stop("Expected SpatRaster objects or file names.", call. = FALSE)
    .if_env$counter <- .if_env$counter + 1L
    keys[i] <- sprintf("ImageFusion_mem_%s_%d.tif", prefix, .if_env$counter)
    .if_env$mem[[keys[i]]] <- xi
  }
  keys
}

.if_unregister <- function(keys) {
  .if_env$mem[keys] <- NULL
  invisible(NULL)
}

# Geometry for an output: the template's geometry, optionally restricted to a pixel window
# area = c(x, y, width, height) (zero based, like the C++ prediction area).
.if_geometry <- function(template, area = NULL) {
  g <- terra::rast(template, nlyrs = 1)
  if (is.null(area)) return(g)
  rs <- terra::res(g)
  xmin <- terra::xmin(g) + area[1] * rs[1]
  ymax <- terra::ymax(g) - area[2] * rs[2]
  terra::rast(nrows = area[4], ncols = area[3],
              xmin = xmin, xmax = xmin + area[3] * rs[1],
              ymin = ymax - area[4] * rs[2], ymax = ymax,
              crs = terra::crs(g))
}

.if_output_to_rast <- function(o, pred_filenames = character(), pred_area = NULL) {
  v <- o$values
  d <- dim(v)
  r <- NULL
  if (nzchar(o$template)) {
    tmpl <- .if_rast(o$template)
    full <- c(terra::nrow(tmpl), terra::ncol(tmpl))
    # Builds with OpenMP run predictions through the Parallelizer, which returns a full size
    # image with undefined values outside the prediction area; builds without OpenMP (e.g.
    # macOS) return only the prediction area. Crop, so that all platforms give the same result.
    if (o$name %in% pred_filenames && !is.null(pred_area) && all(d[1:2] == full) &&
        any(pred_area[c(4, 3)] != full)) {
      rows <- pred_area[2] + seq_len(pred_area[4])
      cols <- pred_area[1] + seq_len(pred_area[3])
      v <- v[rows, cols, , drop = FALSE]
      d <- dim(v)
    }
    if (o$name %in% pred_filenames && !is.null(pred_area) && all(d[1:2] == pred_area[c(4, 3)])) {
      g <- .if_geometry(tmpl, pred_area)
    } else if (all(d[1:2] == full)) {
      g <- .if_geometry(tmpl)
    } else if (!is.null(pred_area) && all(d[1:2] == pred_area[c(4, 3)])) {
      g <- .if_geometry(tmpl, pred_area)
    } else {
      g <- NULL
    }
    if (!is.null(g))
      r <- terra::rast(v, extent = terra::ext(g), crs = terra::crs(g))
  }
  if (is.null(r))
    r <- terra::rast(v)
  r
}

.if_write <- function(r, filename, type, nodata) {
  dt <- names(.if_types)[match(type, .if_types)]
  gdal <- if (grepl("\\.tiff?$", filename, ignore.case = TRUE)) "COMPRESS=LZW" else ""
  if (is.na(nodata)) {
    terra::writeRaster(r, filename, datatype = dt, overwrite = TRUE, gdal = gdal)
  } else {
    terra::writeRaster(r, filename, datatype = dt, NAflag = nodata, overwrite = TRUE, gdal = gdal)
  }
  invisible(filename)
}

# Write the outputs of a C++ job to the requested files, or collect them (SpatRaster interface)
.if_handle_outputs <- function(outputs, pred_filenames = character(), pred_area = NULL) {
  for (o in outputs) {
    r <- .if_output_to_rast(o, pred_filenames, pred_area)
    if (isTRUE(.if_env$collect)) {
      .if_env$results[[o$name]] <- r
    } else {
      .if_write(r, o$name, o$type, o$nodata)
    }
  }
  invisible(vapply(outputs, function(o) o$name, character(1)))
}

# Run expr with output collection switched on; returns the collected outputs
.if_collect <- function(expr) {
  old_collect <- .if_env$collect
  old_results <- .if_env$results
  .if_env$collect <- TRUE
  .if_env$results <- list()
  on.exit({
    .if_env$collect <- old_collect
    .if_env$results <- old_results
  })
  force(expr)
  .if_env$results
}
