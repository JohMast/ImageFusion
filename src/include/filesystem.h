#ifndef FILESYSTEM_H
#define FILESYSTEM_H

/*
 * Small string-based path helpers. The original versions wrapped GDAL's CPL functions; these
 * reproduce their behaviour for the few functions the package needs (extension without dot,
 * stem without directory and extension) so that output file names are unchanged.
 */

#include <string>

namespace imagefusion {

class filesystem {
public:
    /// true if the key is registered in memory (see memio.h) or a file with this path exists
    static bool exists(std::string const& p);
    /// file name without directory and without the last extension (like CPLGetBasename)
    static std::string stem(std::string const& p);
    /// file name without directory (like CPLGetFilename)
    static std::string filename(std::string const& p);
    /// last extension without the dot, or empty (like CPLGetExtension)
    static std::string extension(std::string const& p);
};

}  // namespace imagefusion

#endif /* FILESYSTEM_H */
