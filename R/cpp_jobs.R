# R-level entry points with the signatures of the former Rcpp functions.
#
# The C++ jobs no longer read or write files. They are exported under internal names
# (.cpp_*_job), get their images through terra (see terra_io.R) and return the images they
# produced. These functions keep the old interface for the *_job and *_task wrappers: they
# run the C++ job and then write the outputs to the requested files (or collect them, for the
# SpatRaster interface).

execute_estarfm_job_cpp <- function(input_filenames, input_resolutions, input_dates, pred_dates, pred_filenames,
                                    pred_area, winsize, date1, date3, n_cores, use_local_tol,
                                    use_quality_weighted_regression, output_masks, use_nodata_value, verbose,
                                    uncertainty_factor, number_classes, data_range_min, data_range_max,
                                    hightag, lowtag, MASKIMG_options, MASKRANGE_options) {
  outputs <- .cpp_estarfm_job(list(), input_filenames, input_resolutions, input_dates, pred_dates, pred_filenames,
                              pred_area, winsize, date1, date3, n_cores, use_local_tol,
                              use_quality_weighted_regression, output_masks, use_nodata_value, verbose,
                              uncertainty_factor, number_classes, data_range_min, data_range_max,
                              hightag, lowtag, MASKIMG_options, MASKRANGE_options)
  .if_handle_outputs(outputs, pred_filenames, pred_area)
}

execute_starfm_job_cpp <- function(input_filenames, input_resolutions, input_dates, pred_dates, pred_filenames,
                                   pred_area, winsize, date1, date3, n_cores, output_masks, use_nodata_value,
                                   use_strict_filtering, use_temp_diff_for_weights, do_copy_on_zero_diff,
                                   double_pair_mode, verbose, number_classes, logscale_factor,
                                   spectral_uncertainty, temporal_uncertainty, hightag, lowtag,
                                   MASKIMG_options, MASKRANGE_options) {
  outputs <- .cpp_starfm_job(list(), input_filenames, input_resolutions, input_dates, pred_dates, pred_filenames,
                             pred_area, winsize, date1, date3, n_cores, output_masks, use_nodata_value,
                             use_strict_filtering, use_temp_diff_for_weights, do_copy_on_zero_diff,
                             double_pair_mode, verbose, number_classes, logscale_factor,
                             spectral_uncertainty, temporal_uncertainty, hightag, lowtag,
                             MASKIMG_options, MASKRANGE_options)
  .if_handle_outputs(outputs, pred_filenames, pred_area)
}

execute_fitfc_job_cpp <- function(input_filenames, input_resolutions, input_dates, pred_dates, pred_filenames,
                                  pred_area, winsize, date1, n_neighbors, output_masks, use_nodata_value,
                                  verbose, resolution_factor, hightag, lowtag, MASKIMG_options, MASKRANGE_options) {
  outputs <- .cpp_fitfc_job(list(), input_filenames, input_resolutions, input_dates, pred_dates, pred_filenames,
                            pred_area, winsize, date1, n_neighbors, output_masks, use_nodata_value,
                            verbose, resolution_factor, hightag, lowtag, MASKIMG_options, MASKRANGE_options)
  .if_handle_outputs(outputs, pred_filenames, pred_area)
}

execute_imginterp_job_cpp <- function(verbose, input_string) {
  outputs <- .cpp_imginterp_job(list(), verbose, input_string)
  .if_handle_outputs(outputs)
}
