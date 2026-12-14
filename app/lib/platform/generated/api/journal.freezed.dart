// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'journal.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$ActionContent {





@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ActionContent);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'ActionContent()';
}


}

/// @nodoc
class $ActionContentCopyWith<$Res>  {
$ActionContentCopyWith(ActionContent _, $Res Function(ActionContent) __);
}


/// Adds pattern-matching-related methods to [ActionContent].
extension ActionContentPatterns on ActionContent {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( ActionContent_Record value)?  record,TResult Function( ActionContent_Event value)?  event,required TResult orElse(),}){
final _that = this;
switch (_that) {
case ActionContent_Record() when record != null:
return record(_that);case ActionContent_Event() when event != null:
return event(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( ActionContent_Record value)  record,required TResult Function( ActionContent_Event value)  event,}){
final _that = this;
switch (_that) {
case ActionContent_Record():
return record(_that);case ActionContent_Event():
return event(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( ActionContent_Record value)?  record,TResult? Function( ActionContent_Event value)?  event,}){
final _that = this;
switch (_that) {
case ActionContent_Record() when record != null:
return record(_that);case ActionContent_Event() when event != null:
return event(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( RecordValue value,  String? note,  String? replaces)?  record,TResult Function( EventKind kind,  String? message,  BodyZone? bodyZone)?  event,required TResult orElse(),}) {final _that = this;
switch (_that) {
case ActionContent_Record() when record != null:
return record(_that.value,_that.note,_that.replaces);case ActionContent_Event() when event != null:
return event(_that.kind,_that.message,_that.bodyZone);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( RecordValue value,  String? note,  String? replaces)  record,required TResult Function( EventKind kind,  String? message,  BodyZone? bodyZone)  event,}) {final _that = this;
switch (_that) {
case ActionContent_Record():
return record(_that.value,_that.note,_that.replaces);case ActionContent_Event():
return event(_that.kind,_that.message,_that.bodyZone);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( RecordValue value,  String? note,  String? replaces)?  record,TResult? Function( EventKind kind,  String? message,  BodyZone? bodyZone)?  event,}) {final _that = this;
switch (_that) {
case ActionContent_Record() when record != null:
return record(_that.value,_that.note,_that.replaces);case ActionContent_Event() when event != null:
return event(_that.kind,_that.message,_that.bodyZone);case _:
  return null;

}
}

}

/// @nodoc


class ActionContent_Record extends ActionContent {
  const ActionContent_Record({required this.value, this.note, this.replaces}): super._();
  

 final  RecordValue value;
 final  String? note;
 final  String? replaces;

/// Create a copy of ActionContent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ActionContent_RecordCopyWith<ActionContent_Record> get copyWith => _$ActionContent_RecordCopyWithImpl<ActionContent_Record>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ActionContent_Record&&(identical(other.value, value) || other.value == value)&&(identical(other.note, note) || other.note == note)&&(identical(other.replaces, replaces) || other.replaces == replaces));
}


@override
int get hashCode => Object.hash(runtimeType,value,note,replaces);

@override
String toString() {
  return 'ActionContent.record(value: $value, note: $note, replaces: $replaces)';
}


}

/// @nodoc
abstract mixin class $ActionContent_RecordCopyWith<$Res> implements $ActionContentCopyWith<$Res> {
  factory $ActionContent_RecordCopyWith(ActionContent_Record value, $Res Function(ActionContent_Record) _then) = _$ActionContent_RecordCopyWithImpl;
@useResult
$Res call({
 RecordValue value, String? note, String? replaces
});


$RecordValueCopyWith<$Res> get value;

}
/// @nodoc
class _$ActionContent_RecordCopyWithImpl<$Res>
    implements $ActionContent_RecordCopyWith<$Res> {
  _$ActionContent_RecordCopyWithImpl(this._self, this._then);

  final ActionContent_Record _self;
  final $Res Function(ActionContent_Record) _then;

/// Create a copy of ActionContent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? value = null,Object? note = freezed,Object? replaces = freezed,}) {
  return _then(ActionContent_Record(
value: null == value ? _self.value : value // ignore: cast_nullable_to_non_nullable
as RecordValue,note: freezed == note ? _self.note : note // ignore: cast_nullable_to_non_nullable
as String?,replaces: freezed == replaces ? _self.replaces : replaces // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

/// Create a copy of ActionContent
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$RecordValueCopyWith<$Res> get value {
  
  return $RecordValueCopyWith<$Res>(_self.value, (value) {
    return _then(_self.copyWith(value: value));
  });
}
}

/// @nodoc


class ActionContent_Event extends ActionContent {
  const ActionContent_Event({required this.kind, this.message, this.bodyZone}): super._();
  

 final  EventKind kind;
 final  String? message;
 final  BodyZone? bodyZone;

/// Create a copy of ActionContent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ActionContent_EventCopyWith<ActionContent_Event> get copyWith => _$ActionContent_EventCopyWithImpl<ActionContent_Event>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ActionContent_Event&&(identical(other.kind, kind) || other.kind == kind)&&(identical(other.message, message) || other.message == message)&&(identical(other.bodyZone, bodyZone) || other.bodyZone == bodyZone));
}


@override
int get hashCode => Object.hash(runtimeType,kind,message,bodyZone);

@override
String toString() {
  return 'ActionContent.event(kind: $kind, message: $message, bodyZone: $bodyZone)';
}


}

/// @nodoc
abstract mixin class $ActionContent_EventCopyWith<$Res> implements $ActionContentCopyWith<$Res> {
  factory $ActionContent_EventCopyWith(ActionContent_Event value, $Res Function(ActionContent_Event) _then) = _$ActionContent_EventCopyWithImpl;
@useResult
$Res call({
 EventKind kind, String? message, BodyZone? bodyZone
});




}
/// @nodoc
class _$ActionContent_EventCopyWithImpl<$Res>
    implements $ActionContent_EventCopyWith<$Res> {
  _$ActionContent_EventCopyWithImpl(this._self, this._then);

  final ActionContent_Event _self;
  final $Res Function(ActionContent_Event) _then;

/// Create a copy of ActionContent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? kind = null,Object? message = freezed,Object? bodyZone = freezed,}) {
  return _then(ActionContent_Event(
kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as EventKind,message: freezed == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String?,bodyZone: freezed == bodyZone ? _self.bodyZone : bodyZone // ignore: cast_nullable_to_non_nullable
as BodyZone?,
  ));
}


}

/// @nodoc
mixin _$ManualOutcome {





@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ManualOutcome);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'ManualOutcome()';
}


}

/// @nodoc
class $ManualOutcomeCopyWith<$Res>  {
$ManualOutcomeCopyWith(ManualOutcome _, $Res Function(ManualOutcome) __);
}


/// Adds pattern-matching-related methods to [ManualOutcome].
extension ManualOutcomePatterns on ManualOutcome {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( ManualOutcome_NeedsConfirmation value)?  needsConfirmation,TResult Function( ManualOutcome_Saved value)?  saved,required TResult orElse(),}){
final _that = this;
switch (_that) {
case ManualOutcome_NeedsConfirmation() when needsConfirmation != null:
return needsConfirmation(_that);case ManualOutcome_Saved() when saved != null:
return saved(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( ManualOutcome_NeedsConfirmation value)  needsConfirmation,required TResult Function( ManualOutcome_Saved value)  saved,}){
final _that = this;
switch (_that) {
case ManualOutcome_NeedsConfirmation():
return needsConfirmation(_that);case ManualOutcome_Saved():
return saved(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( ManualOutcome_NeedsConfirmation value)?  needsConfirmation,TResult? Function( ManualOutcome_Saved value)?  saved,}){
final _that = this;
switch (_that) {
case ManualOutcome_NeedsConfirmation() when needsConfirmation != null:
return needsConfirmation(_that);case ManualOutcome_Saved() when saved != null:
return saved(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( PreparedAction prepared)?  needsConfirmation,TResult Function( ManualReceipt receipt)?  saved,required TResult orElse(),}) {final _that = this;
switch (_that) {
case ManualOutcome_NeedsConfirmation() when needsConfirmation != null:
return needsConfirmation(_that.prepared);case ManualOutcome_Saved() when saved != null:
return saved(_that.receipt);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( PreparedAction prepared)  needsConfirmation,required TResult Function( ManualReceipt receipt)  saved,}) {final _that = this;
switch (_that) {
case ManualOutcome_NeedsConfirmation():
return needsConfirmation(_that.prepared);case ManualOutcome_Saved():
return saved(_that.receipt);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( PreparedAction prepared)?  needsConfirmation,TResult? Function( ManualReceipt receipt)?  saved,}) {final _that = this;
switch (_that) {
case ManualOutcome_NeedsConfirmation() when needsConfirmation != null:
return needsConfirmation(_that.prepared);case ManualOutcome_Saved() when saved != null:
return saved(_that.receipt);case _:
  return null;

}
}

}

/// @nodoc


class ManualOutcome_NeedsConfirmation extends ManualOutcome {
  const ManualOutcome_NeedsConfirmation({required this.prepared}): super._();
  

 final  PreparedAction prepared;

/// Create a copy of ManualOutcome
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ManualOutcome_NeedsConfirmationCopyWith<ManualOutcome_NeedsConfirmation> get copyWith => _$ManualOutcome_NeedsConfirmationCopyWithImpl<ManualOutcome_NeedsConfirmation>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ManualOutcome_NeedsConfirmation&&(identical(other.prepared, prepared) || other.prepared == prepared));
}


@override
int get hashCode => Object.hash(runtimeType,prepared);

@override
String toString() {
  return 'ManualOutcome.needsConfirmation(prepared: $prepared)';
}


}

/// @nodoc
abstract mixin class $ManualOutcome_NeedsConfirmationCopyWith<$Res> implements $ManualOutcomeCopyWith<$Res> {
  factory $ManualOutcome_NeedsConfirmationCopyWith(ManualOutcome_NeedsConfirmation value, $Res Function(ManualOutcome_NeedsConfirmation) _then) = _$ManualOutcome_NeedsConfirmationCopyWithImpl;
@useResult
$Res call({
 PreparedAction prepared
});




}
/// @nodoc
class _$ManualOutcome_NeedsConfirmationCopyWithImpl<$Res>
    implements $ManualOutcome_NeedsConfirmationCopyWith<$Res> {
  _$ManualOutcome_NeedsConfirmationCopyWithImpl(this._self, this._then);

  final ManualOutcome_NeedsConfirmation _self;
  final $Res Function(ManualOutcome_NeedsConfirmation) _then;

/// Create a copy of ManualOutcome
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? prepared = null,}) {
  return _then(ManualOutcome_NeedsConfirmation(
prepared: null == prepared ? _self.prepared : prepared // ignore: cast_nullable_to_non_nullable
as PreparedAction,
  ));
}


}

/// @nodoc


class ManualOutcome_Saved extends ManualOutcome {
  const ManualOutcome_Saved({required this.receipt}): super._();
  

 final  ManualReceipt receipt;

/// Create a copy of ManualOutcome
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ManualOutcome_SavedCopyWith<ManualOutcome_Saved> get copyWith => _$ManualOutcome_SavedCopyWithImpl<ManualOutcome_Saved>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ManualOutcome_Saved&&(identical(other.receipt, receipt) || other.receipt == receipt));
}


@override
int get hashCode => Object.hash(runtimeType,receipt);

@override
String toString() {
  return 'ManualOutcome.saved(receipt: $receipt)';
}


}

/// @nodoc
abstract mixin class $ManualOutcome_SavedCopyWith<$Res> implements $ManualOutcomeCopyWith<$Res> {
  factory $ManualOutcome_SavedCopyWith(ManualOutcome_Saved value, $Res Function(ManualOutcome_Saved) _then) = _$ManualOutcome_SavedCopyWithImpl;
@useResult
$Res call({
 ManualReceipt receipt
});




}
/// @nodoc
class _$ManualOutcome_SavedCopyWithImpl<$Res>
    implements $ManualOutcome_SavedCopyWith<$Res> {
  _$ManualOutcome_SavedCopyWithImpl(this._self, this._then);

  final ManualOutcome_Saved _self;
  final $Res Function(ManualOutcome_Saved) _then;

/// Create a copy of ManualOutcome
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? receipt = null,}) {
  return _then(ManualOutcome_Saved(
receipt: null == receipt ? _self.receipt : receipt // ignore: cast_nullable_to_non_nullable
as ManualReceipt,
  ));
}


}

/// @nodoc
mixin _$RecordValue {





@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is RecordValue);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'RecordValue()';
}


}

/// @nodoc
class $RecordValueCopyWith<$Res>  {
$RecordValueCopyWith(RecordValue _, $Res Function(RecordValue) __);
}


/// Adds pattern-matching-related methods to [RecordValue].
extension RecordValuePatterns on RecordValue {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( RecordValue_HeartRate value)?  heartRate,TResult Function( RecordValue_BloodPressure value)?  bloodPressure,TResult Function( RecordValue_BodyTemperature value)?  bodyTemperature,TResult Function( RecordValue_Glucose value)?  glucose,TResult Function( RecordValue_Sleep value)?  sleep,TResult Function( RecordValue_Mood value)?  mood,TResult Function( RecordValue_OxygenInBlood value)?  oxygenInBlood,TResult Function( RecordValue_SpaceRadiation value)?  spaceRadiation,TResult Function( RecordValue_DistanceFromEarth value)?  distanceFromEarth,TResult Function( RecordValue_Nutrition value)?  nutrition,TResult Function( RecordValue_Symptom value)?  symptom,required TResult orElse(),}){
final _that = this;
switch (_that) {
case RecordValue_HeartRate() when heartRate != null:
return heartRate(_that);case RecordValue_BloodPressure() when bloodPressure != null:
return bloodPressure(_that);case RecordValue_BodyTemperature() when bodyTemperature != null:
return bodyTemperature(_that);case RecordValue_Glucose() when glucose != null:
return glucose(_that);case RecordValue_Sleep() when sleep != null:
return sleep(_that);case RecordValue_Mood() when mood != null:
return mood(_that);case RecordValue_OxygenInBlood() when oxygenInBlood != null:
return oxygenInBlood(_that);case RecordValue_SpaceRadiation() when spaceRadiation != null:
return spaceRadiation(_that);case RecordValue_DistanceFromEarth() when distanceFromEarth != null:
return distanceFromEarth(_that);case RecordValue_Nutrition() when nutrition != null:
return nutrition(_that);case RecordValue_Symptom() when symptom != null:
return symptom(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( RecordValue_HeartRate value)  heartRate,required TResult Function( RecordValue_BloodPressure value)  bloodPressure,required TResult Function( RecordValue_BodyTemperature value)  bodyTemperature,required TResult Function( RecordValue_Glucose value)  glucose,required TResult Function( RecordValue_Sleep value)  sleep,required TResult Function( RecordValue_Mood value)  mood,required TResult Function( RecordValue_OxygenInBlood value)  oxygenInBlood,required TResult Function( RecordValue_SpaceRadiation value)  spaceRadiation,required TResult Function( RecordValue_DistanceFromEarth value)  distanceFromEarth,required TResult Function( RecordValue_Nutrition value)  nutrition,required TResult Function( RecordValue_Symptom value)  symptom,}){
final _that = this;
switch (_that) {
case RecordValue_HeartRate():
return heartRate(_that);case RecordValue_BloodPressure():
return bloodPressure(_that);case RecordValue_BodyTemperature():
return bodyTemperature(_that);case RecordValue_Glucose():
return glucose(_that);case RecordValue_Sleep():
return sleep(_that);case RecordValue_Mood():
return mood(_that);case RecordValue_OxygenInBlood():
return oxygenInBlood(_that);case RecordValue_SpaceRadiation():
return spaceRadiation(_that);case RecordValue_DistanceFromEarth():
return distanceFromEarth(_that);case RecordValue_Nutrition():
return nutrition(_that);case RecordValue_Symptom():
return symptom(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( RecordValue_HeartRate value)?  heartRate,TResult? Function( RecordValue_BloodPressure value)?  bloodPressure,TResult? Function( RecordValue_BodyTemperature value)?  bodyTemperature,TResult? Function( RecordValue_Glucose value)?  glucose,TResult? Function( RecordValue_Sleep value)?  sleep,TResult? Function( RecordValue_Mood value)?  mood,TResult? Function( RecordValue_OxygenInBlood value)?  oxygenInBlood,TResult? Function( RecordValue_SpaceRadiation value)?  spaceRadiation,TResult? Function( RecordValue_DistanceFromEarth value)?  distanceFromEarth,TResult? Function( RecordValue_Nutrition value)?  nutrition,TResult? Function( RecordValue_Symptom value)?  symptom,}){
final _that = this;
switch (_that) {
case RecordValue_HeartRate() when heartRate != null:
return heartRate(_that);case RecordValue_BloodPressure() when bloodPressure != null:
return bloodPressure(_that);case RecordValue_BodyTemperature() when bodyTemperature != null:
return bodyTemperature(_that);case RecordValue_Glucose() when glucose != null:
return glucose(_that);case RecordValue_Sleep() when sleep != null:
return sleep(_that);case RecordValue_Mood() when mood != null:
return mood(_that);case RecordValue_OxygenInBlood() when oxygenInBlood != null:
return oxygenInBlood(_that);case RecordValue_SpaceRadiation() when spaceRadiation != null:
return spaceRadiation(_that);case RecordValue_DistanceFromEarth() when distanceFromEarth != null:
return distanceFromEarth(_that);case RecordValue_Nutrition() when nutrition != null:
return nutrition(_that);case RecordValue_Symptom() when symptom != null:
return symptom(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( double bpm)?  heartRate,TResult Function( BloodPressureMmHg field0)?  bloodPressure,TResult Function( double celsius)?  bodyTemperature,TResult Function( double mgDl)?  glucose,TResult Function( SleepWindow field0)?  sleep,TResult Function( int score)?  mood,TResult Function( double percentage)?  oxygenInBlood,TResult Function( double usvH)?  spaceRadiation,TResult Function( double km)?  distanceFromEarth,TResult Function( double kcal)?  nutrition,TResult Function( SymptomReading field0)?  symptom,required TResult orElse(),}) {final _that = this;
switch (_that) {
case RecordValue_HeartRate() when heartRate != null:
return heartRate(_that.bpm);case RecordValue_BloodPressure() when bloodPressure != null:
return bloodPressure(_that.field0);case RecordValue_BodyTemperature() when bodyTemperature != null:
return bodyTemperature(_that.celsius);case RecordValue_Glucose() when glucose != null:
return glucose(_that.mgDl);case RecordValue_Sleep() when sleep != null:
return sleep(_that.field0);case RecordValue_Mood() when mood != null:
return mood(_that.score);case RecordValue_OxygenInBlood() when oxygenInBlood != null:
return oxygenInBlood(_that.percentage);case RecordValue_SpaceRadiation() when spaceRadiation != null:
return spaceRadiation(_that.usvH);case RecordValue_DistanceFromEarth() when distanceFromEarth != null:
return distanceFromEarth(_that.km);case RecordValue_Nutrition() when nutrition != null:
return nutrition(_that.kcal);case RecordValue_Symptom() when symptom != null:
return symptom(_that.field0);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( double bpm)  heartRate,required TResult Function( BloodPressureMmHg field0)  bloodPressure,required TResult Function( double celsius)  bodyTemperature,required TResult Function( double mgDl)  glucose,required TResult Function( SleepWindow field0)  sleep,required TResult Function( int score)  mood,required TResult Function( double percentage)  oxygenInBlood,required TResult Function( double usvH)  spaceRadiation,required TResult Function( double km)  distanceFromEarth,required TResult Function( double kcal)  nutrition,required TResult Function( SymptomReading field0)  symptom,}) {final _that = this;
switch (_that) {
case RecordValue_HeartRate():
return heartRate(_that.bpm);case RecordValue_BloodPressure():
return bloodPressure(_that.field0);case RecordValue_BodyTemperature():
return bodyTemperature(_that.celsius);case RecordValue_Glucose():
return glucose(_that.mgDl);case RecordValue_Sleep():
return sleep(_that.field0);case RecordValue_Mood():
return mood(_that.score);case RecordValue_OxygenInBlood():
return oxygenInBlood(_that.percentage);case RecordValue_SpaceRadiation():
return spaceRadiation(_that.usvH);case RecordValue_DistanceFromEarth():
return distanceFromEarth(_that.km);case RecordValue_Nutrition():
return nutrition(_that.kcal);case RecordValue_Symptom():
return symptom(_that.field0);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( double bpm)?  heartRate,TResult? Function( BloodPressureMmHg field0)?  bloodPressure,TResult? Function( double celsius)?  bodyTemperature,TResult? Function( double mgDl)?  glucose,TResult? Function( SleepWindow field0)?  sleep,TResult? Function( int score)?  mood,TResult? Function( double percentage)?  oxygenInBlood,TResult? Function( double usvH)?  spaceRadiation,TResult? Function( double km)?  distanceFromEarth,TResult? Function( double kcal)?  nutrition,TResult? Function( SymptomReading field0)?  symptom,}) {final _that = this;
switch (_that) {
case RecordValue_HeartRate() when heartRate != null:
return heartRate(_that.bpm);case RecordValue_BloodPressure() when bloodPressure != null:
return bloodPressure(_that.field0);case RecordValue_BodyTemperature() when bodyTemperature != null:
return bodyTemperature(_that.celsius);case RecordValue_Glucose() when glucose != null:
return glucose(_that.mgDl);case RecordValue_Sleep() when sleep != null:
return sleep(_that.field0);case RecordValue_Mood() when mood != null:
return mood(_that.score);case RecordValue_OxygenInBlood() when oxygenInBlood != null:
return oxygenInBlood(_that.percentage);case RecordValue_SpaceRadiation() when spaceRadiation != null:
return spaceRadiation(_that.usvH);case RecordValue_DistanceFromEarth() when distanceFromEarth != null:
return distanceFromEarth(_that.km);case RecordValue_Nutrition() when nutrition != null:
return nutrition(_that.kcal);case RecordValue_Symptom() when symptom != null:
return symptom(_that.field0);case _:
  return null;

}
}

}

/// @nodoc


class RecordValue_HeartRate extends RecordValue {
  const RecordValue_HeartRate({required this.bpm}): super._();
  

 final  double bpm;

/// Create a copy of RecordValue
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$RecordValue_HeartRateCopyWith<RecordValue_HeartRate> get copyWith => _$RecordValue_HeartRateCopyWithImpl<RecordValue_HeartRate>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is RecordValue_HeartRate&&(identical(other.bpm, bpm) || other.bpm == bpm));
}


@override
int get hashCode => Object.hash(runtimeType,bpm);

@override
String toString() {
  return 'RecordValue.heartRate(bpm: $bpm)';
}


}

/// @nodoc
abstract mixin class $RecordValue_HeartRateCopyWith<$Res> implements $RecordValueCopyWith<$Res> {
  factory $RecordValue_HeartRateCopyWith(RecordValue_HeartRate value, $Res Function(RecordValue_HeartRate) _then) = _$RecordValue_HeartRateCopyWithImpl;
@useResult
$Res call({
 double bpm
});




}
/// @nodoc
class _$RecordValue_HeartRateCopyWithImpl<$Res>
    implements $RecordValue_HeartRateCopyWith<$Res> {
  _$RecordValue_HeartRateCopyWithImpl(this._self, this._then);

  final RecordValue_HeartRate _self;
  final $Res Function(RecordValue_HeartRate) _then;

/// Create a copy of RecordValue
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? bpm = null,}) {
  return _then(RecordValue_HeartRate(
bpm: null == bpm ? _self.bpm : bpm // ignore: cast_nullable_to_non_nullable
as double,
  ));
}


}

/// @nodoc


class RecordValue_BloodPressure extends RecordValue {
  const RecordValue_BloodPressure(this.field0): super._();
  

 final  BloodPressureMmHg field0;

/// Create a copy of RecordValue
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$RecordValue_BloodPressureCopyWith<RecordValue_BloodPressure> get copyWith => _$RecordValue_BloodPressureCopyWithImpl<RecordValue_BloodPressure>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is RecordValue_BloodPressure&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode => Object.hash(runtimeType,field0);

@override
String toString() {
  return 'RecordValue.bloodPressure(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $RecordValue_BloodPressureCopyWith<$Res> implements $RecordValueCopyWith<$Res> {
  factory $RecordValue_BloodPressureCopyWith(RecordValue_BloodPressure value, $Res Function(RecordValue_BloodPressure) _then) = _$RecordValue_BloodPressureCopyWithImpl;
@useResult
$Res call({
 BloodPressureMmHg field0
});




}
/// @nodoc
class _$RecordValue_BloodPressureCopyWithImpl<$Res>
    implements $RecordValue_BloodPressureCopyWith<$Res> {
  _$RecordValue_BloodPressureCopyWithImpl(this._self, this._then);

  final RecordValue_BloodPressure _self;
  final $Res Function(RecordValue_BloodPressure) _then;

/// Create a copy of RecordValue
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(RecordValue_BloodPressure(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as BloodPressureMmHg,
  ));
}


}

/// @nodoc


class RecordValue_BodyTemperature extends RecordValue {
  const RecordValue_BodyTemperature({required this.celsius}): super._();
  

 final  double celsius;

/// Create a copy of RecordValue
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$RecordValue_BodyTemperatureCopyWith<RecordValue_BodyTemperature> get copyWith => _$RecordValue_BodyTemperatureCopyWithImpl<RecordValue_BodyTemperature>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is RecordValue_BodyTemperature&&(identical(other.celsius, celsius) || other.celsius == celsius));
}


@override
int get hashCode => Object.hash(runtimeType,celsius);

@override
String toString() {
  return 'RecordValue.bodyTemperature(celsius: $celsius)';
}


}

/// @nodoc
abstract mixin class $RecordValue_BodyTemperatureCopyWith<$Res> implements $RecordValueCopyWith<$Res> {
  factory $RecordValue_BodyTemperatureCopyWith(RecordValue_BodyTemperature value, $Res Function(RecordValue_BodyTemperature) _then) = _$RecordValue_BodyTemperatureCopyWithImpl;
@useResult
$Res call({
 double celsius
});




}
/// @nodoc
class _$RecordValue_BodyTemperatureCopyWithImpl<$Res>
    implements $RecordValue_BodyTemperatureCopyWith<$Res> {
  _$RecordValue_BodyTemperatureCopyWithImpl(this._self, this._then);

  final RecordValue_BodyTemperature _self;
  final $Res Function(RecordValue_BodyTemperature) _then;

/// Create a copy of RecordValue
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? celsius = null,}) {
  return _then(RecordValue_BodyTemperature(
celsius: null == celsius ? _self.celsius : celsius // ignore: cast_nullable_to_non_nullable
as double,
  ));
}


}

/// @nodoc


class RecordValue_Glucose extends RecordValue {
  const RecordValue_Glucose({required this.mgDl}): super._();
  

 final  double mgDl;

/// Create a copy of RecordValue
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$RecordValue_GlucoseCopyWith<RecordValue_Glucose> get copyWith => _$RecordValue_GlucoseCopyWithImpl<RecordValue_Glucose>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is RecordValue_Glucose&&(identical(other.mgDl, mgDl) || other.mgDl == mgDl));
}


@override
int get hashCode => Object.hash(runtimeType,mgDl);

@override
String toString() {
  return 'RecordValue.glucose(mgDl: $mgDl)';
}


}

/// @nodoc
abstract mixin class $RecordValue_GlucoseCopyWith<$Res> implements $RecordValueCopyWith<$Res> {
  factory $RecordValue_GlucoseCopyWith(RecordValue_Glucose value, $Res Function(RecordValue_Glucose) _then) = _$RecordValue_GlucoseCopyWithImpl;
@useResult
$Res call({
 double mgDl
});




}
/// @nodoc
class _$RecordValue_GlucoseCopyWithImpl<$Res>
    implements $RecordValue_GlucoseCopyWith<$Res> {
  _$RecordValue_GlucoseCopyWithImpl(this._self, this._then);

  final RecordValue_Glucose _self;
  final $Res Function(RecordValue_Glucose) _then;

/// Create a copy of RecordValue
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? mgDl = null,}) {
  return _then(RecordValue_Glucose(
mgDl: null == mgDl ? _self.mgDl : mgDl // ignore: cast_nullable_to_non_nullable
as double,
  ));
}


}

/// @nodoc


class RecordValue_Sleep extends RecordValue {
  const RecordValue_Sleep(this.field0): super._();
  

 final  SleepWindow field0;

/// Create a copy of RecordValue
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$RecordValue_SleepCopyWith<RecordValue_Sleep> get copyWith => _$RecordValue_SleepCopyWithImpl<RecordValue_Sleep>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is RecordValue_Sleep&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode => Object.hash(runtimeType,field0);

@override
String toString() {
  return 'RecordValue.sleep(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $RecordValue_SleepCopyWith<$Res> implements $RecordValueCopyWith<$Res> {
  factory $RecordValue_SleepCopyWith(RecordValue_Sleep value, $Res Function(RecordValue_Sleep) _then) = _$RecordValue_SleepCopyWithImpl;
@useResult
$Res call({
 SleepWindow field0
});




}
/// @nodoc
class _$RecordValue_SleepCopyWithImpl<$Res>
    implements $RecordValue_SleepCopyWith<$Res> {
  _$RecordValue_SleepCopyWithImpl(this._self, this._then);

  final RecordValue_Sleep _self;
  final $Res Function(RecordValue_Sleep) _then;

/// Create a copy of RecordValue
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(RecordValue_Sleep(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as SleepWindow,
  ));
}


}

/// @nodoc


class RecordValue_Mood extends RecordValue {
  const RecordValue_Mood({required this.score}): super._();
  

 final  int score;

/// Create a copy of RecordValue
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$RecordValue_MoodCopyWith<RecordValue_Mood> get copyWith => _$RecordValue_MoodCopyWithImpl<RecordValue_Mood>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is RecordValue_Mood&&(identical(other.score, score) || other.score == score));
}


@override
int get hashCode => Object.hash(runtimeType,score);

@override
String toString() {
  return 'RecordValue.mood(score: $score)';
}


}

/// @nodoc
abstract mixin class $RecordValue_MoodCopyWith<$Res> implements $RecordValueCopyWith<$Res> {
  factory $RecordValue_MoodCopyWith(RecordValue_Mood value, $Res Function(RecordValue_Mood) _then) = _$RecordValue_MoodCopyWithImpl;
@useResult
$Res call({
 int score
});




}
/// @nodoc
class _$RecordValue_MoodCopyWithImpl<$Res>
    implements $RecordValue_MoodCopyWith<$Res> {
  _$RecordValue_MoodCopyWithImpl(this._self, this._then);

  final RecordValue_Mood _self;
  final $Res Function(RecordValue_Mood) _then;

/// Create a copy of RecordValue
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? score = null,}) {
  return _then(RecordValue_Mood(
score: null == score ? _self.score : score // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

/// @nodoc


class RecordValue_OxygenInBlood extends RecordValue {
  const RecordValue_OxygenInBlood({required this.percentage}): super._();
  

 final  double percentage;

/// Create a copy of RecordValue
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$RecordValue_OxygenInBloodCopyWith<RecordValue_OxygenInBlood> get copyWith => _$RecordValue_OxygenInBloodCopyWithImpl<RecordValue_OxygenInBlood>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is RecordValue_OxygenInBlood&&(identical(other.percentage, percentage) || other.percentage == percentage));
}


@override
int get hashCode => Object.hash(runtimeType,percentage);

@override
String toString() {
  return 'RecordValue.oxygenInBlood(percentage: $percentage)';
}


}

/// @nodoc
abstract mixin class $RecordValue_OxygenInBloodCopyWith<$Res> implements $RecordValueCopyWith<$Res> {
  factory $RecordValue_OxygenInBloodCopyWith(RecordValue_OxygenInBlood value, $Res Function(RecordValue_OxygenInBlood) _then) = _$RecordValue_OxygenInBloodCopyWithImpl;
@useResult
$Res call({
 double percentage
});




}
/// @nodoc
class _$RecordValue_OxygenInBloodCopyWithImpl<$Res>
    implements $RecordValue_OxygenInBloodCopyWith<$Res> {
  _$RecordValue_OxygenInBloodCopyWithImpl(this._self, this._then);

  final RecordValue_OxygenInBlood _self;
  final $Res Function(RecordValue_OxygenInBlood) _then;

/// Create a copy of RecordValue
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? percentage = null,}) {
  return _then(RecordValue_OxygenInBlood(
percentage: null == percentage ? _self.percentage : percentage // ignore: cast_nullable_to_non_nullable
as double,
  ));
}


}

/// @nodoc


class RecordValue_SpaceRadiation extends RecordValue {
  const RecordValue_SpaceRadiation({required this.usvH}): super._();
  

 final  double usvH;

/// Create a copy of RecordValue
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$RecordValue_SpaceRadiationCopyWith<RecordValue_SpaceRadiation> get copyWith => _$RecordValue_SpaceRadiationCopyWithImpl<RecordValue_SpaceRadiation>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is RecordValue_SpaceRadiation&&(identical(other.usvH, usvH) || other.usvH == usvH));
}


@override
int get hashCode => Object.hash(runtimeType,usvH);

@override
String toString() {
  return 'RecordValue.spaceRadiation(usvH: $usvH)';
}


}

/// @nodoc
abstract mixin class $RecordValue_SpaceRadiationCopyWith<$Res> implements $RecordValueCopyWith<$Res> {
  factory $RecordValue_SpaceRadiationCopyWith(RecordValue_SpaceRadiation value, $Res Function(RecordValue_SpaceRadiation) _then) = _$RecordValue_SpaceRadiationCopyWithImpl;
@useResult
$Res call({
 double usvH
});




}
/// @nodoc
class _$RecordValue_SpaceRadiationCopyWithImpl<$Res>
    implements $RecordValue_SpaceRadiationCopyWith<$Res> {
  _$RecordValue_SpaceRadiationCopyWithImpl(this._self, this._then);

  final RecordValue_SpaceRadiation _self;
  final $Res Function(RecordValue_SpaceRadiation) _then;

/// Create a copy of RecordValue
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? usvH = null,}) {
  return _then(RecordValue_SpaceRadiation(
usvH: null == usvH ? _self.usvH : usvH // ignore: cast_nullable_to_non_nullable
as double,
  ));
}


}

/// @nodoc


class RecordValue_DistanceFromEarth extends RecordValue {
  const RecordValue_DistanceFromEarth({required this.km}): super._();
  

 final  double km;

/// Create a copy of RecordValue
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$RecordValue_DistanceFromEarthCopyWith<RecordValue_DistanceFromEarth> get copyWith => _$RecordValue_DistanceFromEarthCopyWithImpl<RecordValue_DistanceFromEarth>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is RecordValue_DistanceFromEarth&&(identical(other.km, km) || other.km == km));
}


@override
int get hashCode => Object.hash(runtimeType,km);

@override
String toString() {
  return 'RecordValue.distanceFromEarth(km: $km)';
}


}

/// @nodoc
abstract mixin class $RecordValue_DistanceFromEarthCopyWith<$Res> implements $RecordValueCopyWith<$Res> {
  factory $RecordValue_DistanceFromEarthCopyWith(RecordValue_DistanceFromEarth value, $Res Function(RecordValue_DistanceFromEarth) _then) = _$RecordValue_DistanceFromEarthCopyWithImpl;
@useResult
$Res call({
 double km
});




}
/// @nodoc
class _$RecordValue_DistanceFromEarthCopyWithImpl<$Res>
    implements $RecordValue_DistanceFromEarthCopyWith<$Res> {
  _$RecordValue_DistanceFromEarthCopyWithImpl(this._self, this._then);

  final RecordValue_DistanceFromEarth _self;
  final $Res Function(RecordValue_DistanceFromEarth) _then;

/// Create a copy of RecordValue
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? km = null,}) {
  return _then(RecordValue_DistanceFromEarth(
km: null == km ? _self.km : km // ignore: cast_nullable_to_non_nullable
as double,
  ));
}


}

/// @nodoc


class RecordValue_Nutrition extends RecordValue {
  const RecordValue_Nutrition({required this.kcal}): super._();
  

 final  double kcal;

/// Create a copy of RecordValue
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$RecordValue_NutritionCopyWith<RecordValue_Nutrition> get copyWith => _$RecordValue_NutritionCopyWithImpl<RecordValue_Nutrition>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is RecordValue_Nutrition&&(identical(other.kcal, kcal) || other.kcal == kcal));
}


@override
int get hashCode => Object.hash(runtimeType,kcal);

@override
String toString() {
  return 'RecordValue.nutrition(kcal: $kcal)';
}


}

/// @nodoc
abstract mixin class $RecordValue_NutritionCopyWith<$Res> implements $RecordValueCopyWith<$Res> {
  factory $RecordValue_NutritionCopyWith(RecordValue_Nutrition value, $Res Function(RecordValue_Nutrition) _then) = _$RecordValue_NutritionCopyWithImpl;
@useResult
$Res call({
 double kcal
});




}
/// @nodoc
class _$RecordValue_NutritionCopyWithImpl<$Res>
    implements $RecordValue_NutritionCopyWith<$Res> {
  _$RecordValue_NutritionCopyWithImpl(this._self, this._then);

  final RecordValue_Nutrition _self;
  final $Res Function(RecordValue_Nutrition) _then;

/// Create a copy of RecordValue
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? kcal = null,}) {
  return _then(RecordValue_Nutrition(
kcal: null == kcal ? _self.kcal : kcal // ignore: cast_nullable_to_non_nullable
as double,
  ));
}


}

/// @nodoc


class RecordValue_Symptom extends RecordValue {
  const RecordValue_Symptom(this.field0): super._();
  

 final  SymptomReading field0;

/// Create a copy of RecordValue
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$RecordValue_SymptomCopyWith<RecordValue_Symptom> get copyWith => _$RecordValue_SymptomCopyWithImpl<RecordValue_Symptom>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is RecordValue_Symptom&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode => Object.hash(runtimeType,field0);

@override
String toString() {
  return 'RecordValue.symptom(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $RecordValue_SymptomCopyWith<$Res> implements $RecordValueCopyWith<$Res> {
  factory $RecordValue_SymptomCopyWith(RecordValue_Symptom value, $Res Function(RecordValue_Symptom) _then) = _$RecordValue_SymptomCopyWithImpl;
@useResult
$Res call({
 SymptomReading field0
});




}
/// @nodoc
class _$RecordValue_SymptomCopyWithImpl<$Res>
    implements $RecordValue_SymptomCopyWith<$Res> {
  _$RecordValue_SymptomCopyWithImpl(this._self, this._then);

  final RecordValue_Symptom _self;
  final $Res Function(RecordValue_Symptom) _then;

/// Create a copy of RecordValue
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(RecordValue_Symptom(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as SymptomReading,
  ));
}


}

// dart format on
