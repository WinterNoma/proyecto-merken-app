// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'status.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$EvaluationCause {





@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is EvaluationCause);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'EvaluationCause()';
}


}

/// @nodoc
class $EvaluationCauseCopyWith<$Res>  {
$EvaluationCauseCopyWith(EvaluationCause _, $Res Function(EvaluationCause) __);
}


/// Adds pattern-matching-related methods to [EvaluationCause].
extension EvaluationCausePatterns on EvaluationCause {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( EvaluationCause_Indicator value)?  indicator,TResult Function( EvaluationCause_Symptom value)?  symptom,TResult Function( EvaluationCause_Event value)?  event,required TResult orElse(),}){
final _that = this;
switch (_that) {
case EvaluationCause_Indicator() when indicator != null:
return indicator(_that);case EvaluationCause_Symptom() when symptom != null:
return symptom(_that);case EvaluationCause_Event() when event != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( EvaluationCause_Indicator value)  indicator,required TResult Function( EvaluationCause_Symptom value)  symptom,required TResult Function( EvaluationCause_Event value)  event,}){
final _that = this;
switch (_that) {
case EvaluationCause_Indicator():
return indicator(_that);case EvaluationCause_Symptom():
return symptom(_that);case EvaluationCause_Event():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( EvaluationCause_Indicator value)?  indicator,TResult? Function( EvaluationCause_Symptom value)?  symptom,TResult? Function( EvaluationCause_Event value)?  event,}){
final _that = this;
switch (_that) {
case EvaluationCause_Indicator() when indicator != null:
return indicator(_that);case EvaluationCause_Symptom() when symptom != null:
return symptom(_that);case EvaluationCause_Event() when event != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( Indicator indicator)?  indicator,TResult Function( BodyZone bodyZone)?  symptom,TResult Function( EventKind kind)?  event,required TResult orElse(),}) {final _that = this;
switch (_that) {
case EvaluationCause_Indicator() when indicator != null:
return indicator(_that.indicator);case EvaluationCause_Symptom() when symptom != null:
return symptom(_that.bodyZone);case EvaluationCause_Event() when event != null:
return event(_that.kind);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( Indicator indicator)  indicator,required TResult Function( BodyZone bodyZone)  symptom,required TResult Function( EventKind kind)  event,}) {final _that = this;
switch (_that) {
case EvaluationCause_Indicator():
return indicator(_that.indicator);case EvaluationCause_Symptom():
return symptom(_that.bodyZone);case EvaluationCause_Event():
return event(_that.kind);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( Indicator indicator)?  indicator,TResult? Function( BodyZone bodyZone)?  symptom,TResult? Function( EventKind kind)?  event,}) {final _that = this;
switch (_that) {
case EvaluationCause_Indicator() when indicator != null:
return indicator(_that.indicator);case EvaluationCause_Symptom() when symptom != null:
return symptom(_that.bodyZone);case EvaluationCause_Event() when event != null:
return event(_that.kind);case _:
  return null;

}
}

}

/// @nodoc


class EvaluationCause_Indicator extends EvaluationCause {
  const EvaluationCause_Indicator({required this.indicator}): super._();
  

 final  Indicator indicator;

/// Create a copy of EvaluationCause
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EvaluationCause_IndicatorCopyWith<EvaluationCause_Indicator> get copyWith => _$EvaluationCause_IndicatorCopyWithImpl<EvaluationCause_Indicator>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is EvaluationCause_Indicator&&(identical(other.indicator, indicator) || other.indicator == indicator));
}


@override
int get hashCode => Object.hash(runtimeType,indicator);

@override
String toString() {
  return 'EvaluationCause.indicator(indicator: $indicator)';
}


}

/// @nodoc
abstract mixin class $EvaluationCause_IndicatorCopyWith<$Res> implements $EvaluationCauseCopyWith<$Res> {
  factory $EvaluationCause_IndicatorCopyWith(EvaluationCause_Indicator value, $Res Function(EvaluationCause_Indicator) _then) = _$EvaluationCause_IndicatorCopyWithImpl;
@useResult
$Res call({
 Indicator indicator
});




}
/// @nodoc
class _$EvaluationCause_IndicatorCopyWithImpl<$Res>
    implements $EvaluationCause_IndicatorCopyWith<$Res> {
  _$EvaluationCause_IndicatorCopyWithImpl(this._self, this._then);

  final EvaluationCause_Indicator _self;
  final $Res Function(EvaluationCause_Indicator) _then;

/// Create a copy of EvaluationCause
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? indicator = null,}) {
  return _then(EvaluationCause_Indicator(
indicator: null == indicator ? _self.indicator : indicator // ignore: cast_nullable_to_non_nullable
as Indicator,
  ));
}


}

/// @nodoc


class EvaluationCause_Symptom extends EvaluationCause {
  const EvaluationCause_Symptom({required this.bodyZone}): super._();
  

 final  BodyZone bodyZone;

/// Create a copy of EvaluationCause
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EvaluationCause_SymptomCopyWith<EvaluationCause_Symptom> get copyWith => _$EvaluationCause_SymptomCopyWithImpl<EvaluationCause_Symptom>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is EvaluationCause_Symptom&&(identical(other.bodyZone, bodyZone) || other.bodyZone == bodyZone));
}


@override
int get hashCode => Object.hash(runtimeType,bodyZone);

@override
String toString() {
  return 'EvaluationCause.symptom(bodyZone: $bodyZone)';
}


}

/// @nodoc
abstract mixin class $EvaluationCause_SymptomCopyWith<$Res> implements $EvaluationCauseCopyWith<$Res> {
  factory $EvaluationCause_SymptomCopyWith(EvaluationCause_Symptom value, $Res Function(EvaluationCause_Symptom) _then) = _$EvaluationCause_SymptomCopyWithImpl;
@useResult
$Res call({
 BodyZone bodyZone
});




}
/// @nodoc
class _$EvaluationCause_SymptomCopyWithImpl<$Res>
    implements $EvaluationCause_SymptomCopyWith<$Res> {
  _$EvaluationCause_SymptomCopyWithImpl(this._self, this._then);

  final EvaluationCause_Symptom _self;
  final $Res Function(EvaluationCause_Symptom) _then;

/// Create a copy of EvaluationCause
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? bodyZone = null,}) {
  return _then(EvaluationCause_Symptom(
bodyZone: null == bodyZone ? _self.bodyZone : bodyZone // ignore: cast_nullable_to_non_nullable
as BodyZone,
  ));
}


}

/// @nodoc


class EvaluationCause_Event extends EvaluationCause {
  const EvaluationCause_Event({required this.kind}): super._();
  

 final  EventKind kind;

/// Create a copy of EvaluationCause
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EvaluationCause_EventCopyWith<EvaluationCause_Event> get copyWith => _$EvaluationCause_EventCopyWithImpl<EvaluationCause_Event>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is EvaluationCause_Event&&(identical(other.kind, kind) || other.kind == kind));
}


@override
int get hashCode => Object.hash(runtimeType,kind);

@override
String toString() {
  return 'EvaluationCause.event(kind: $kind)';
}


}

/// @nodoc
abstract mixin class $EvaluationCause_EventCopyWith<$Res> implements $EvaluationCauseCopyWith<$Res> {
  factory $EvaluationCause_EventCopyWith(EvaluationCause_Event value, $Res Function(EvaluationCause_Event) _then) = _$EvaluationCause_EventCopyWithImpl;
@useResult
$Res call({
 EventKind kind
});




}
/// @nodoc
class _$EvaluationCause_EventCopyWithImpl<$Res>
    implements $EvaluationCause_EventCopyWith<$Res> {
  _$EvaluationCause_EventCopyWithImpl(this._self, this._then);

  final EvaluationCause_Event _self;
  final $Res Function(EvaluationCause_Event) _then;

/// Create a copy of EvaluationCause
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? kind = null,}) {
  return _then(EvaluationCause_Event(
kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as EventKind,
  ));
}


}

// dart format on
