#' Imagefusion: A package for fusion of images
#'
#' @description Implementation of Time-Series fusion.
#' @section Outline:
#' \code{ImageFusion} provides implementations of the following time-series fusion algorithms:
#' \itemize{
#' \item ESTARFM
#' \item FITFC
#' \item STARFM
#' } 
#' More algorithms will be added over time.
#' Also provides \link{imginterp_task} and \link{imginterp}, utility functions for the linear interpolation of masked or missing values.
#' @section Implementation:
#' The algorithms are implemented in C++ using 'OpenCV' and 'Boost'. Raster files are read and written with 'terra'.
#' @section Usage:
#' \itemize{
#' \item With SpatRaster objects: \link{starfm}, \link{estarfm}, \link{fitfc} and \link{imginterp} take and return SpatRasters.
#' \item With files: \link{imagefusion_task} sets up a complete time-series fusion task. The algorithm-specific functions \link{fitfc_job}, \link{estarfm_job} and \link{starfm_job} execute individual jobs and write the results to disk.
#' }
#'
#' @name ImageFusion
#' @aliases ImageFusion-package
#' @keywords internal
#' @author Christof Kaufmann (C++)
#' @author Johannes Mast (R)
#' @useDynLib ImageFusion, .registration = TRUE
#' @importFrom Rcpp evalCpp
#' @md
NULL