DateTime utcFromMilliseconds(int ms) =>
    DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);

R? mapOptional<T, R>(T? value, R? Function(T) convert) =>
    value == null ? null : convert(value);
