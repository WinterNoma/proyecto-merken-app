// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'crew.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$ImportTarget {





@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ImportTarget);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'ImportTarget()';
}


}

/// @nodoc
class $ImportTargetCopyWith<$Res>  {
$ImportTargetCopyWith(ImportTarget _, $Res Function(ImportTarget) __);
}


/// Adds pattern-matching-related methods to [ImportTarget].
extension ImportTargetPatterns on ImportTarget {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( ImportTarget_Feed value)?  feed,TResult Function( ImportTarget_Archive value)?  archive,required TResult orElse(),}){
final _that = this;
switch (_that) {
case ImportTarget_Feed() when feed != null:
return feed(_that);case ImportTarget_Archive() when archive != null:
return archive(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( ImportTarget_Feed value)  feed,required TResult Function( ImportTarget_Archive value)  archive,}){
final _that = this;
switch (_that) {
case ImportTarget_Feed():
return feed(_that);case ImportTarget_Archive():
return archive(_that);}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( ImportTarget_Feed value)?  feed,TResult? Function( ImportTarget_Archive value)?  archive,}){
final _that = this;
switch (_that) {
case ImportTarget_Feed() when feed != null:
return feed(_that);case ImportTarget_Archive() when archive != null:
return archive(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( CrewKey member)?  feed,TResult Function( String astronautId)?  archive,required TResult orElse(),}) {final _that = this;
switch (_that) {
case ImportTarget_Feed() when feed != null:
return feed(_that.member);case ImportTarget_Archive() when archive != null:
return archive(_that.astronautId);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( CrewKey member)  feed,required TResult Function( String astronautId)  archive,}) {final _that = this;
switch (_that) {
case ImportTarget_Feed():
return feed(_that.member);case ImportTarget_Archive():
return archive(_that.astronautId);}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( CrewKey member)?  feed,TResult? Function( String astronautId)?  archive,}) {final _that = this;
switch (_that) {
case ImportTarget_Feed() when feed != null:
return feed(_that.member);case ImportTarget_Archive() when archive != null:
return archive(_that.astronautId);case _:
  return null;

}
}

}

/// @nodoc


class ImportTarget_Feed extends ImportTarget {
  const ImportTarget_Feed({required this.member}): super._();
  

 final  CrewKey member;

/// Create a copy of ImportTarget
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ImportTarget_FeedCopyWith<ImportTarget_Feed> get copyWith => _$ImportTarget_FeedCopyWithImpl<ImportTarget_Feed>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ImportTarget_Feed&&(identical(other.member, member) || other.member == member));
}


@override
int get hashCode => Object.hash(runtimeType,member);

@override
String toString() {
  return 'ImportTarget.feed(member: $member)';
}


}

/// @nodoc
abstract mixin class $ImportTarget_FeedCopyWith<$Res> implements $ImportTargetCopyWith<$Res> {
  factory $ImportTarget_FeedCopyWith(ImportTarget_Feed value, $Res Function(ImportTarget_Feed) _then) = _$ImportTarget_FeedCopyWithImpl;
@useResult
$Res call({
 CrewKey member
});




}
/// @nodoc
class _$ImportTarget_FeedCopyWithImpl<$Res>
    implements $ImportTarget_FeedCopyWith<$Res> {
  _$ImportTarget_FeedCopyWithImpl(this._self, this._then);

  final ImportTarget_Feed _self;
  final $Res Function(ImportTarget_Feed) _then;

/// Create a copy of ImportTarget
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? member = null,}) {
  return _then(ImportTarget_Feed(
member: null == member ? _self.member : member // ignore: cast_nullable_to_non_nullable
as CrewKey,
  ));
}


}

/// @nodoc


class ImportTarget_Archive extends ImportTarget {
  const ImportTarget_Archive({required this.astronautId}): super._();
  

 final  String astronautId;

/// Create a copy of ImportTarget
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ImportTarget_ArchiveCopyWith<ImportTarget_Archive> get copyWith => _$ImportTarget_ArchiveCopyWithImpl<ImportTarget_Archive>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ImportTarget_Archive&&(identical(other.astronautId, astronautId) || other.astronautId == astronautId));
}


@override
int get hashCode => Object.hash(runtimeType,astronautId);

@override
String toString() {
  return 'ImportTarget.archive(astronautId: $astronautId)';
}


}

/// @nodoc
abstract mixin class $ImportTarget_ArchiveCopyWith<$Res> implements $ImportTargetCopyWith<$Res> {
  factory $ImportTarget_ArchiveCopyWith(ImportTarget_Archive value, $Res Function(ImportTarget_Archive) _then) = _$ImportTarget_ArchiveCopyWithImpl;
@useResult
$Res call({
 String astronautId
});




}
/// @nodoc
class _$ImportTarget_ArchiveCopyWithImpl<$Res>
    implements $ImportTarget_ArchiveCopyWith<$Res> {
  _$ImportTarget_ArchiveCopyWithImpl(this._self, this._then);

  final ImportTarget_Archive _self;
  final $Res Function(ImportTarget_Archive) _then;

/// Create a copy of ImportTarget
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? astronautId = null,}) {
  return _then(ImportTarget_Archive(
astronautId: null == astronautId ? _self.astronautId : astronautId // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc
mixin _$TelemetryReading {





@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TelemetryReading);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'TelemetryReading()';
}


}

/// @nodoc
class $TelemetryReadingCopyWith<$Res>  {
$TelemetryReadingCopyWith(TelemetryReading _, $Res Function(TelemetryReading) __);
}


/// Adds pattern-matching-related methods to [TelemetryReading].
extension TelemetryReadingPatterns on TelemetryReading {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( TelemetryReading_Scalar value)?  scalar,TResult Function( TelemetryReading_Pressure value)?  pressure,TResult Function( TelemetryReading_Mood value)?  mood,required TResult orElse(),}){
final _that = this;
switch (_that) {
case TelemetryReading_Scalar() when scalar != null:
return scalar(_that);case TelemetryReading_Pressure() when pressure != null:
return pressure(_that);case TelemetryReading_Mood() when mood != null:
return mood(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( TelemetryReading_Scalar value)  scalar,required TResult Function( TelemetryReading_Pressure value)  pressure,required TResult Function( TelemetryReading_Mood value)  mood,}){
final _that = this;
switch (_that) {
case TelemetryReading_Scalar():
return scalar(_that);case TelemetryReading_Pressure():
return pressure(_that);case TelemetryReading_Mood():
return mood(_that);}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( TelemetryReading_Scalar value)?  scalar,TResult? Function( TelemetryReading_Pressure value)?  pressure,TResult? Function( TelemetryReading_Mood value)?  mood,}){
final _that = this;
switch (_that) {
case TelemetryReading_Scalar() when scalar != null:
return scalar(_that);case TelemetryReading_Pressure() when pressure != null:
return pressure(_that);case TelemetryReading_Mood() when mood != null:
return mood(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( TelemetryMetric metric,  double value,  String unit)?  scalar,TResult Function( double systolicMmHg,  double diastolicMmHg)?  pressure,TResult Function( String label)?  mood,required TResult orElse(),}) {final _that = this;
switch (_that) {
case TelemetryReading_Scalar() when scalar != null:
return scalar(_that.metric,_that.value,_that.unit);case TelemetryReading_Pressure() when pressure != null:
return pressure(_that.systolicMmHg,_that.diastolicMmHg);case TelemetryReading_Mood() when mood != null:
return mood(_that.label);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( TelemetryMetric metric,  double value,  String unit)  scalar,required TResult Function( double systolicMmHg,  double diastolicMmHg)  pressure,required TResult Function( String label)  mood,}) {final _that = this;
switch (_that) {
case TelemetryReading_Scalar():
return scalar(_that.metric,_that.value,_that.unit);case TelemetryReading_Pressure():
return pressure(_that.systolicMmHg,_that.diastolicMmHg);case TelemetryReading_Mood():
return mood(_that.label);}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( TelemetryMetric metric,  double value,  String unit)?  scalar,TResult? Function( double systolicMmHg,  double diastolicMmHg)?  pressure,TResult? Function( String label)?  mood,}) {final _that = this;
switch (_that) {
case TelemetryReading_Scalar() when scalar != null:
return scalar(_that.metric,_that.value,_that.unit);case TelemetryReading_Pressure() when pressure != null:
return pressure(_that.systolicMmHg,_that.diastolicMmHg);case TelemetryReading_Mood() when mood != null:
return mood(_that.label);case _:
  return null;

}
}

}

/// @nodoc


class TelemetryReading_Scalar extends TelemetryReading {
  const TelemetryReading_Scalar({required this.metric, required this.value, required this.unit}): super._();
  

 final  TelemetryMetric metric;
 final  double value;
 final  String unit;

/// Create a copy of TelemetryReading
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TelemetryReading_ScalarCopyWith<TelemetryReading_Scalar> get copyWith => _$TelemetryReading_ScalarCopyWithImpl<TelemetryReading_Scalar>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TelemetryReading_Scalar&&(identical(other.metric, metric) || other.metric == metric)&&(identical(other.value, value) || other.value == value)&&(identical(other.unit, unit) || other.unit == unit));
}


@override
int get hashCode => Object.hash(runtimeType,metric,value,unit);

@override
String toString() {
  return 'TelemetryReading.scalar(metric: $metric, value: $value, unit: $unit)';
}


}

/// @nodoc
abstract mixin class $TelemetryReading_ScalarCopyWith<$Res> implements $TelemetryReadingCopyWith<$Res> {
  factory $TelemetryReading_ScalarCopyWith(TelemetryReading_Scalar value, $Res Function(TelemetryReading_Scalar) _then) = _$TelemetryReading_ScalarCopyWithImpl;
@useResult
$Res call({
 TelemetryMetric metric, double value, String unit
});




}
/// @nodoc
class _$TelemetryReading_ScalarCopyWithImpl<$Res>
    implements $TelemetryReading_ScalarCopyWith<$Res> {
  _$TelemetryReading_ScalarCopyWithImpl(this._self, this._then);

  final TelemetryReading_Scalar _self;
  final $Res Function(TelemetryReading_Scalar) _then;

/// Create a copy of TelemetryReading
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? metric = null,Object? value = null,Object? unit = null,}) {
  return _then(TelemetryReading_Scalar(
metric: null == metric ? _self.metric : metric // ignore: cast_nullable_to_non_nullable
as TelemetryMetric,value: null == value ? _self.value : value // ignore: cast_nullable_to_non_nullable
as double,unit: null == unit ? _self.unit : unit // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class TelemetryReading_Pressure extends TelemetryReading {
  const TelemetryReading_Pressure({required this.systolicMmHg, required this.diastolicMmHg}): super._();
  

 final  double systolicMmHg;
 final  double diastolicMmHg;

/// Create a copy of TelemetryReading
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TelemetryReading_PressureCopyWith<TelemetryReading_Pressure> get copyWith => _$TelemetryReading_PressureCopyWithImpl<TelemetryReading_Pressure>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TelemetryReading_Pressure&&(identical(other.systolicMmHg, systolicMmHg) || other.systolicMmHg == systolicMmHg)&&(identical(other.diastolicMmHg, diastolicMmHg) || other.diastolicMmHg == diastolicMmHg));
}


@override
int get hashCode => Object.hash(runtimeType,systolicMmHg,diastolicMmHg);

@override
String toString() {
  return 'TelemetryReading.pressure(systolicMmHg: $systolicMmHg, diastolicMmHg: $diastolicMmHg)';
}


}

/// @nodoc
abstract mixin class $TelemetryReading_PressureCopyWith<$Res> implements $TelemetryReadingCopyWith<$Res> {
  factory $TelemetryReading_PressureCopyWith(TelemetryReading_Pressure value, $Res Function(TelemetryReading_Pressure) _then) = _$TelemetryReading_PressureCopyWithImpl;
@useResult
$Res call({
 double systolicMmHg, double diastolicMmHg
});




}
/// @nodoc
class _$TelemetryReading_PressureCopyWithImpl<$Res>
    implements $TelemetryReading_PressureCopyWith<$Res> {
  _$TelemetryReading_PressureCopyWithImpl(this._self, this._then);

  final TelemetryReading_Pressure _self;
  final $Res Function(TelemetryReading_Pressure) _then;

/// Create a copy of TelemetryReading
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? systolicMmHg = null,Object? diastolicMmHg = null,}) {
  return _then(TelemetryReading_Pressure(
systolicMmHg: null == systolicMmHg ? _self.systolicMmHg : systolicMmHg // ignore: cast_nullable_to_non_nullable
as double,diastolicMmHg: null == diastolicMmHg ? _self.diastolicMmHg : diastolicMmHg // ignore: cast_nullable_to_non_nullable
as double,
  ));
}


}

/// @nodoc


class TelemetryReading_Mood extends TelemetryReading {
  const TelemetryReading_Mood({required this.label}): super._();
  

 final  String label;

/// Create a copy of TelemetryReading
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TelemetryReading_MoodCopyWith<TelemetryReading_Mood> get copyWith => _$TelemetryReading_MoodCopyWithImpl<TelemetryReading_Mood>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TelemetryReading_Mood&&(identical(other.label, label) || other.label == label));
}


@override
int get hashCode => Object.hash(runtimeType,label);

@override
String toString() {
  return 'TelemetryReading.mood(label: $label)';
}


}

/// @nodoc
abstract mixin class $TelemetryReading_MoodCopyWith<$Res> implements $TelemetryReadingCopyWith<$Res> {
  factory $TelemetryReading_MoodCopyWith(TelemetryReading_Mood value, $Res Function(TelemetryReading_Mood) _then) = _$TelemetryReading_MoodCopyWithImpl;
@useResult
$Res call({
 String label
});




}
/// @nodoc
class _$TelemetryReading_MoodCopyWithImpl<$Res>
    implements $TelemetryReading_MoodCopyWith<$Res> {
  _$TelemetryReading_MoodCopyWithImpl(this._self, this._then);

  final TelemetryReading_Mood _self;
  final $Res Function(TelemetryReading_Mood) _then;

/// Create a copy of TelemetryReading
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? label = null,}) {
  return _then(TelemetryReading_Mood(
label: null == label ? _self.label : label // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on
