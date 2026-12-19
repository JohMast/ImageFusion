/*
 * GDAL-free implementation of imagefusion::FileFormat.
 *
 * The C++ code no longer reads or writes files itself (see memio.h); FileFormat is only used
 * to derive output file extensions. Formats are identified by their file extension, using the
 * GDAL driver names of the original implementation so that output file names stay the same.
 *
 * Original FileFormat: Copyright (c) Christof Kaufmann, Hochschule Bochum (BSD-3-Clause).
 */

#include <algorithm>
#include <cctype>

#include "fileformat.h"
#include "filesystem.h"

namespace imagefusion {

namespace {

struct FormatEntry {
    const char* driver;
    const char* ext;      // default extension (GDAL_DMD_EXTENSION)
    const char* allExts;  // all extensions (GDAL_DMD_EXTENSIONS)
    const char* longName;
};

const FormatEntry formatTable[] = {
    {"GTiff",  "tif",  "tif tiff", "GeoTIFF"},
    {"HFA",    "img",  "img",      "Erdas Imagine Images (.img)"},
    {"ENVI",   "",     "",         "ENVI .hdr Labelled"},
    {"PNG",    "png",  "png",      "Portable Network Graphics"},
    {"JPEG",   "jpg",  "jpg jpeg", "JPEG JFIF"},
    {"BMP",    "bmp",  "bmp",      "MS Windows Device Independent Bitmap"},
    {"netCDF", "nc",   "nc",       "Network Common Data Format"},
    {"VRT",    "vrt",  "vrt",      "Virtual Raster"},
    {"GPKG",   "gpkg", "gpkg",     "GeoPackage"},
    {"SAGA",   "sdat", "sdat",     "SAGA GIS Binary Grid (.sdat, .sg-grd-z)"},
    {"RST",    "rst",  "rst",      "Idrisi Raster A.1"},
    {"AAIGrid","asc",  "asc",      "Arc/Info ASCII Grid"},
};

FormatEntry const* findDriver(std::string const& driver) {
    for (auto const& e : formatTable)
        if (driver == e.driver)
            return &e;
    return nullptr;
}

std::string lower(std::string s) {
    std::transform(s.begin(), s.end(), s.begin(), [](unsigned char c) { return std::tolower(c); });
    return s;
}

} /* anonymous namespace */


FileFormat const FileFormat::unsupported{};


std::string FileFormat::fileExtension() const {
    FormatEntry const* e = findDriver(driverName);
    return e ? e->ext : "";
}


std::string FileFormat::allFileExtensions() const {
    FormatEntry const* e = findDriver(driverName);
    return e ? e->allExts : "";
}


std::string FileFormat::longName() const {
    FormatEntry const* e = findDriver(driverName);
    return e ? e->longName : "";
}


bool FileFormat::isSupported(std::string const& fmtStr) {
    return findDriver(fmtStr) != nullptr;
}


FileFormat FileFormat::fromFileExtension(std::string fileExt) {
    fileExt = lower(fileExt);
    if (!fileExt.empty() && fileExt.front() == '.')
        fileExt.erase(0, 1);
    if (fileExt.empty())
        return unsupported;

    for (auto const& e : formatTable) {
        std::string all = std::string(" ") + e.allExts + " ";
        if (all.find(" " + fileExt + " ") != std::string::npos)
            return FileFormat(e.driver);
    }
    return unsupported;
}


FileFormat FileFormat::fromFile(std::string filename) {
    // GDAL used to open the file to find its driver. The images now live in memory, so the
    // format is derived from the file extension instead.
    return fromFileExtension(filesystem::extension(filename));
}


std::vector<FileFormat> FileFormat::supportedFormats() {
    std::vector<FileFormat> fmts;
    for (auto const& e : formatTable)
        fmts.push_back(FileFormat(e.driver));
    return fmts;
}

} /* namespace imagefusion */
