#include <fstream>

#include "filesystem.h"
#include "memio.h"

namespace imagefusion {

std::string filesystem::filename(std::string const& p) {
    std::string::size_type pos = p.find_last_of("/\\");
    return pos == std::string::npos ? p : p.substr(pos + 1);
}

std::string filesystem::stem(std::string const& p) {
    std::string f = filename(p);
    std::string::size_type dot = f.find_last_of('.');
    return dot == std::string::npos ? f : f.substr(0, dot);
}

std::string filesystem::extension(std::string const& p) {
    std::string f = filename(p);
    std::string::size_type dot = f.find_last_of('.');
    return dot == std::string::npos ? std::string() : f.substr(dot + 1);
}

bool filesystem::exists(std::string const& p) {
    if (memio::has(p))
        return true;
    std::ifstream f(p);
    return f.good();
}

}  // namespace imagefusion
