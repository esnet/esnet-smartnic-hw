//
// ext_fcn.cpp
//
#include <bm/bm_sim/actions.h>
#include <bm/bm_sim/extern.h>
#include <bm/bm_sim/logger.h>

template <typename... Args>
using ActionPrimitive = bm::ActionPrimitive<Args...>;
using bm::ExternType;

using bm::Data;
using bm::Field;
using bm::Header;

//
// ext_fcn simulates an extern block in P4 behavior models.
// It pipelines the data and sends it back to the P4 processing core (NOP).
//
class ext_fcn : public ExternType {

public:
  BM_EXTERN_ATTRIBUTES {}

  // Vivado 2026.2 passes each single-field struct as a field list.
#ifdef P4BM_EXTERN_FIELD_ARGS
  void apply(const Field &in, Field &out) {
    out.set(in);
  }
#else
  void apply(const Header &in, Header &out) {
    out.get_field(0).set(in.get_field(0));
  }
#endif

};

BM_REGISTER_EXTERN(ext_fcn);
#ifdef P4BM_EXTERN_FIELD_ARGS
BM_REGISTER_EXTERN_METHOD(ext_fcn, apply, const Field &, Field &);
#else
BM_REGISTER_EXTERN_METHOD(ext_fcn, apply, const Header &, Header &);
#endif


