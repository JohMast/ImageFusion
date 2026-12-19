#pragma once

/*
 * In-memory image registry that replaces GDAL file I/O in the R package.
 *
 * The imagefusion C++ code refers to images by file name (in option strings, mask arguments,
 * quality layers, ...). Instead of opening those files with GDAL, Image::read() and GeoInfo
 * look the name up in this registry. Images are either registered up front by R (as numeric
 * arrays, read with terra), or, if a name is not registered yet, loaded on demand by calling
 * the R function ImageFusion:::.if_load_for_cpp(), which also uses terra.
 *
 * Likewise, Image::write() does not create files. It stores a copy of the image together with
 * the requested file name and nodata value. After the C++ job has finished, R collects these
 * outputs and writes them with terra (or returns them as SpatRaster objects).
 *
 * The registry is only used from the main thread: images are loaded before any parallel
 * prediction starts, and writes happen between predictions.
 */

#include <limits>
#include <string>
#include <vector>

#include <Rcpp.h>

#include "image.h"

namespace imagefusion {
namespace memio {

/// Per-image meta information that the C++ code needs (everything else is handled in R)
struct Meta {
    double nodata = std::numeric_limits<double>::quiet_NaN();
    bool hasNodata = false;
};

/// An image that the C++ code "wrote"
struct Output {
    std::string name;          ///< file name the C++ code wanted to write to
    Image img;                 ///< deep copy of the image
    Meta meta;                 ///< nodata value to use when writing
    std::string templateName;  ///< key of the image whose georeference applies, "" if unknown
};

/// Size, channels, type and nodata of an image, as GeoInfo needs them
struct Info {
    unsigned int channels = 0;
    Size size{0, 0};
    Type baseType = Type::invalid;
    Meta meta;
};

/// Is an image (or its info) with this key known?
bool has(std::string const& key);

/**
 * @brief Get the info of an image without loading its values
 *
 * Registered images answer from memory. For other keys, R is asked for the info only
 * (ImageFusion:::.if_info_for_cpp), which does not read pixel values. The info is cached.
 */
Info const& info(std::string const& key);

/**
 * @brief Get an image
 *
 * Registered images are returned as a deep copy, so the registry cannot be modified through
 * the result. Other keys are loaded through R / terra (ImageFusion:::.if_load_for_cpp) and are
 * not kept in the registry, so a long time series is never held in memory at once (like the
 * original GDAL-based code, which read images on demand).
 */
Image image(std::string const& key);

/// Register an image under a key (replaces an existing one)
void addInput(std::string const& key, Image img, Meta m);

/// Store an output image (deep copy)
void storeOutput(std::string const& name, ConstImage const& img, Meta const& m, std::string const& templateName);

/// All outputs in the order they were written
std::vector<Output> const& outputs();

/// Remove all inputs and outputs
void clear();

/**
 * @brief Convert an R array to an Image
 * @param values numeric array with dim (rows, cols, bands) or matrix (rows, cols)
 * @param type base type name: "uint8", "int8", "uint16", "int16", "int32", "float32", "float64"
 * @param m nodata information; NA values are replaced by the nodata value if there is one
 */
Image fromR(Rcpp::RObject const& values, std::string const& type, Meta const& m);

/// Convert an Image to an R numeric array (rows, cols, bands); nodata values become NA
Rcpp::NumericVector toR(ConstImage const& img, Meta const& m);

/// Base type name as used by fromR / toR
std::string typeName(Type t);

/**
 * @brief Scope guard for one call from R
 *
 * Clears the registry, registers the given inputs and clears again on destruction. `inputs` is
 * a named list; each element is a list with `values` (array), `type` (string) and `nodata`
 * (number or NA). The names are the keys under which the C++ code finds the images.
 */
class Session {
public:
    explicit Session(Rcpp::List const& inputs);
    ~Session();
    Session(Session const&) = delete;
    Session& operator=(Session const&) = delete;

    /// List of outputs: each a list(name, values, type, nodata, template)
    Rcpp::List collectOutputs() const;
};

} /* namespace memio */
} /* namespace imagefusion */
