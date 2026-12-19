#pragma once

/*
 * Minimal replacement for the GDAL-based GeoInfo class of the imagefusion library.
 *
 * In the R package, all geographic information (geotransform, CRS, metadata) is handled
 * on the R side with terra. The C++ code only needs to know, for a given image key, how
 * many channels it has, its size, base type and nodata value. These are looked up in the
 * in-memory image registry (see memio.h), which loads images through terra on demand.
 *
 * Original GeoInfo: Copyright (c) Christof Kaufmann, Hochschule Bochum (BSD-3-Clause).
 */

#include <limits>
#include <string>
#include <vector>

#include "imagefusion.h"

namespace imagefusion {

class GeoInfo {
public:
    GeoInfo() = default;

    /**
     * @brief Get the meta information of an image in the registry
     * @param filename is the key of the image (usually its filename). If it is not yet in the
     * registry, it is loaded via terra.
     * @param channels selects channels like when reading (empty means all)
     * @param crop restricts the size like when reading (zero width or height means full size)
     */
    explicit GeoInfo(std::string const& filename,
                     std::vector<int> const& channels = {},
                     Rectangle crop = Rectangle{0, 0, 0, 0});

    std::string filename;
    unsigned int channels = 0;
    Size size{0, 0};
    Type baseType = Type::invalid;

    bool hasNodataValue() const { return has_nodata; }
    double getNodataValue(unsigned int /*channel*/ = 0) const { return nodata; }
    void setNodataValue(double v, unsigned int /*channel*/ = 0) { nodata = v; has_nodata = true; }
    void clearNodataValue() { nodata = std::numeric_limits<double>::quiet_NaN(); has_nodata = false; }

    bool hasSubdatasets() const { return false; }

private:
    double nodata = std::numeric_limits<double>::quiet_NaN();
    bool has_nodata = false;
};

} /* namespace imagefusion */
