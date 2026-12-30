/// Sentinel class to distinguish between "not provided" and "explicitly null" in copyWith methods
///
/// This is used as a default value for optional parameters in copyWith methods.
/// It allows us to differentiate between three states:
/// 1. Parameter not provided (value is _Unset)
/// 2. Parameter explicitly set to null (value is null)
/// 3. Parameter set to a value (value is the actual value)
class Unset {
  const Unset();
}

/// Singleton instance of Unset for use as default parameter value
const unset = Unset();
