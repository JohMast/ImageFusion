#include <cmath>
#include <map>
#include <type_traits>

#include "memio.h"
#include "exceptions.h"

namespace imagefusion {
namespace memio {

namespace {

struct Entry {
    Image img;   // empty for keys of which only the info is known
    Info info;
};

std::map<std::string, Entry>& registry() {
    static std::map<std::string, Entry> r;
    return r;
}

std::vector<Output>& outputStore() {
    static std::vector<Output> o;
    return o;
}

Type parseTypeName(std::string const& type) {
    if (type == "uint8")   return Type::uint8;
    if (type == "int8")    return Type::int8;
    if (type == "uint16")  return Type::uint16;
    if (type == "int16")   return Type::int16;
    if (type == "int32")   return Type::int32;
    if (type == "float32") return Type::float32;
    if (type == "float64") return Type::float64;
    IF_THROW_EXCEPTION(image_type_error("Unknown image data type '" + type + "'."));
}

// Is the nodata value representable in type T? Integer types need an exact match (e.g. -3.4e38
// is no uint8 value, so a mask written with the template's nodata value keeps its zeros).
// Floating point images compare at their own precision, like GDAL does for Float32 bands.
template<typename T>
bool representable(double nd) {
    if (std::is_floating_point<T>::value)
        return true;
    return static_cast<double>(cv::saturate_cast<T>(nd)) == nd;
}

struct FromRFunctor {
    Image& img;
    double const* v;
    int rows, cols, bands;
    Meta const& m;

    template<Type t>
    void operator()() const {
        using T = typename DataType<t>::base_type;
        bool const useNd = m.hasNodata && representable<T>(m.nodata);
        T const nd = useNd ? cv::saturate_cast<T>(m.nodata) : T(0);
        for (int b = 0; b < bands; ++b)
            for (int c = 0; c < cols; ++c)
                for (int r = 0; r < rows; ++r) {
                    double x = v[r + static_cast<std::size_t>(rows) * (c + static_cast<std::size_t>(cols) * b)];
                    T& dst = img.at<T>(c, r, b);
                    if (std::isnan(x) && useNd)
                        dst = nd;
                    else if (std::isnan(x) && !std::is_floating_point<T>::value)
                        dst = T(0);
                    else
                        dst = cv::saturate_cast<T>(x);
                }
    }
};

struct ToRFunctor {
    ConstImage const& img;
    double* v;
    Meta const& m;

    template<Type t>
    void operator()() const {
        using T = typename DataType<t>::base_type;
        int rows = img.height(), cols = img.width(), bands = img.channels();
        bool const useNd = m.hasNodata && representable<T>(m.nodata);
        T const nd = useNd ? cv::saturate_cast<T>(m.nodata) : T(0);
        for (int b = 0; b < bands; ++b)
            for (int c = 0; c < cols; ++c)
                for (int r = 0; r < rows; ++r) {
                    T x = img.at<T>(c, r, b);
                    double& dst = v[r + static_cast<std::size_t>(rows) * (c + static_cast<std::size_t>(cols) * b)];
                    if (useNd && x == nd)
                        dst = NA_REAL;
                    else
                        dst = static_cast<double>(x);
                }
    }
};

Meta metaFromR(Rcpp::RObject const& nodata) {
    Meta m;
    if (!nodata.isNULL()) {
        double nd = Rcpp::as<double>(nodata);
        if (!ISNAN(nd)) {
            m.nodata = nd;
            m.hasNodata = true;
        }
    }
    return m;
}

Rcpp::List callR(std::string const& fun, std::string const& key) {
    try {
        Rcpp::Environment ns = Rcpp::Environment::namespace_env("ImageFusion");
        Rcpp::Function f = ns[fun];
        return f(key);
    }
    catch (std::exception& e) {
        IF_THROW_EXCEPTION(runtime_error("Could not open image '" + key + "' with terra. Either the file does not exist "
                                         "or terra could not read it: " + std::string(e.what())))
                << boost::errinfo_file_name(key);
    }
}

Info infoOf(ConstImage const& img, Meta const& m) {
    Info i;
    i.channels = img.channels();
    i.size = img.size();
    i.baseType = img.basetype();
    i.meta = m;
    return i;
}

} /* anonymous namespace */


bool has(std::string const& key) {
    return registry().count(key) > 0;
}

Info const& info(std::string const& key) {
    auto it = registry().find(key);
    if (it != registry().end())
        return it->second.info;

    // ask R for the info only (no pixel values are read)
    Rcpp::List l = callR(".if_info_for_cpp", key);
    Info i;
    i.channels = Rcpp::as<unsigned int>(l["nlyr"]);
    i.size = Size(Rcpp::as<int>(l["ncol"]), Rcpp::as<int>(l["nrow"]));
    i.baseType = parseTypeName(Rcpp::as<std::string>(l["type"]));
    i.meta = metaFromR(l["nodata"]);
    auto res = registry().emplace(key, Entry{Image{}, i});
    return res.first->second.info;
}

Image image(std::string const& key) {
    auto it = registry().find(key);
    if (it != registry().end() && !it->second.img.empty())
        return it->second.img.clone();

    // not registered: load through R, do not keep the values
    Rcpp::List l = callR(".if_load_for_cpp", key);
    Meta m = metaFromR(l["nodata"]);
    Image img = fromR(l["values"], Rcpp::as<std::string>(l["type"]), m);
    if (it == registry().end())
        registry().emplace(key, Entry{Image{}, infoOf(img, m)});
    return img;
}

void addInput(std::string const& key, Image img, Meta m) {
    Info i = infoOf(img, m);
    registry()[key] = Entry{std::move(img), i};
}

void storeOutput(std::string const& name, ConstImage const& img, Meta const& m, std::string const& templateName) {
    Output o;
    o.name = name;
    o.img = img.clone();
    o.meta = m;
    o.templateName = templateName;
    outputStore().push_back(std::move(o));
}

std::vector<Output> const& outputs() {
    return outputStore();
}

void clear() {
    registry().clear();
    outputStore().clear();
}

std::string typeName(Type t) {
    switch (getBaseType(t)) {
    case Type::uint8:   return "uint8";
    case Type::int8:    return "int8";
    case Type::uint16:  return "uint16";
    case Type::int16:   return "int16";
    case Type::int32:   return "int32";
    case Type::float32: return "float32";
    case Type::float64: return "float64";
    default:            return "invalid";
    }
}

Image fromR(Rcpp::RObject const& values, std::string const& type, Meta const& m) {
    Rcpp::NumericVector v(values); // converts integer / logical to double
    Rcpp::IntegerVector dim = v.attr("dim");
    if (dim.size() < 2 || dim.size() > 3)
        IF_THROW_EXCEPTION(size_error("Image values must be a matrix or a 3D array (rows, cols, bands)."));
    int rows = dim[0], cols = dim[1], bands = dim.size() == 3 ? dim[2] : 1;
    if (rows < 1 || cols < 1 || bands < 1)
        IF_THROW_EXCEPTION(size_error("Zero sized image (here, width: " + std::to_string(cols)
                                      + ", height: " + std::to_string(rows) + ") not supported."));

    Type base = parseTypeName(type);
    Image img(cols, rows, getFullType(base, bands));
    CallBaseTypeFunctor::run(FromRFunctor{img, v.begin(), rows, cols, bands, m}, base);
    return img;
}

Rcpp::NumericVector toR(ConstImage const& img, Meta const& m) {
    int rows = img.height(), cols = img.width(), bands = img.channels();
    Rcpp::NumericVector v(static_cast<R_xlen_t>(rows) * cols * bands);
    CallBaseTypeFunctor::run(ToRFunctor{img, v.begin(), m}, img.basetype());
    v.attr("dim") = Rcpp::IntegerVector::create(rows, cols, bands);
    return v;
}

Session::Session(Rcpp::List const& inputs) {
    clear();
    if (inputs.size() == 0)
        return;
    Rcpp::CharacterVector keys = inputs.names();
    for (R_xlen_t i = 0; i < inputs.size(); ++i) {
        Rcpp::List l = inputs[i];
        Meta m = metaFromR(l["nodata"]);
        addInput(Rcpp::as<std::string>(keys[i]), fromR(l["values"], Rcpp::as<std::string>(l["type"]), m), m);
    }
}

Session::~Session() {
    clear();
}

Rcpp::List Session::collectOutputs() const {
    std::vector<Output> const& outs = outputs();
    Rcpp::List res(outs.size());
    for (std::size_t i = 0; i < outs.size(); ++i) {
        Output const& o = outs[i];
        res[i] = Rcpp::List::create(
                    Rcpp::Named("name")     = o.name,
                    Rcpp::Named("values")   = toR(o.img, o.meta),
                    Rcpp::Named("type")     = typeName(o.img.type()),
                    Rcpp::Named("nodata")   = o.meta.hasNodata ? o.meta.nodata : NA_REAL,
                    Rcpp::Named("template") = o.templateName);
    }
    return res;
}

} /* namespace memio */


// GeoInfo is a thin view on the registry's meta information
GeoInfo::GeoInfo(std::string const& fn, std::vector<int> const& chans, Rectangle crop) : filename(fn) {
    memio::Info const& i = memio::info(fn);
    channels = chans.empty() ? i.channels : static_cast<unsigned int>(chans.size());
    baseType = i.baseType;
    size = i.size;
    if (crop.width != 0 || crop.height != 0 || crop.x != 0 || crop.y != 0) {
        size.width  = crop.width  != 0 ? crop.width  : size.width  - crop.x;
        size.height = crop.height != 0 ? crop.height : size.height - crop.y;
    }
    if (i.meta.hasNodata)
        setNodataValue(i.meta.nodata);
}

} /* namespace imagefusion */
