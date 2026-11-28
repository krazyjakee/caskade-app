// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'api.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$IdentityStatus {





@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is IdentityStatus);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'IdentityStatus()';
}


}

/// @nodoc
class $IdentityStatusCopyWith<$Res>  {
$IdentityStatusCopyWith(IdentityStatus _, $Res Function(IdentityStatus) __);
}


/// Adds pattern-matching-related methods to [IdentityStatus].
extension IdentityStatusPatterns on IdentityStatus {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( IdentityStatus_Ready value)?  ready,TResult Function( IdentityStatus_Missing value)?  missing,TResult Function( IdentityStatus_Corrupted value)?  corrupted,required TResult orElse(),}){
final _that = this;
switch (_that) {
case IdentityStatus_Ready() when ready != null:
return ready(_that);case IdentityStatus_Missing() when missing != null:
return missing(_that);case IdentityStatus_Corrupted() when corrupted != null:
return corrupted(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( IdentityStatus_Ready value)  ready,required TResult Function( IdentityStatus_Missing value)  missing,required TResult Function( IdentityStatus_Corrupted value)  corrupted,}){
final _that = this;
switch (_that) {
case IdentityStatus_Ready():
return ready(_that);case IdentityStatus_Missing():
return missing(_that);case IdentityStatus_Corrupted():
return corrupted(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( IdentityStatus_Ready value)?  ready,TResult? Function( IdentityStatus_Missing value)?  missing,TResult? Function( IdentityStatus_Corrupted value)?  corrupted,}){
final _that = this;
switch (_that) {
case IdentityStatus_Ready() when ready != null:
return ready(_that);case IdentityStatus_Missing() when missing != null:
return missing(_that);case IdentityStatus_Corrupted() when corrupted != null:
return corrupted(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( String endpointId)?  ready,TResult Function()?  missing,TResult Function( String message)?  corrupted,required TResult orElse(),}) {final _that = this;
switch (_that) {
case IdentityStatus_Ready() when ready != null:
return ready(_that.endpointId);case IdentityStatus_Missing() when missing != null:
return missing();case IdentityStatus_Corrupted() when corrupted != null:
return corrupted(_that.message);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( String endpointId)  ready,required TResult Function()  missing,required TResult Function( String message)  corrupted,}) {final _that = this;
switch (_that) {
case IdentityStatus_Ready():
return ready(_that.endpointId);case IdentityStatus_Missing():
return missing();case IdentityStatus_Corrupted():
return corrupted(_that.message);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( String endpointId)?  ready,TResult? Function()?  missing,TResult? Function( String message)?  corrupted,}) {final _that = this;
switch (_that) {
case IdentityStatus_Ready() when ready != null:
return ready(_that.endpointId);case IdentityStatus_Missing() when missing != null:
return missing();case IdentityStatus_Corrupted() when corrupted != null:
return corrupted(_that.message);case _:
  return null;

}
}

}

/// @nodoc


class IdentityStatus_Ready extends IdentityStatus {
  const IdentityStatus_Ready({required this.endpointId}): super._();
  

 final  String endpointId;

/// Create a copy of IdentityStatus
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$IdentityStatus_ReadyCopyWith<IdentityStatus_Ready> get copyWith => _$IdentityStatus_ReadyCopyWithImpl<IdentityStatus_Ready>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is IdentityStatus_Ready&&(identical(other.endpointId, endpointId) || other.endpointId == endpointId));
}


@override
int get hashCode => Object.hash(runtimeType,endpointId);

@override
String toString() {
  return 'IdentityStatus.ready(endpointId: $endpointId)';
}


}

/// @nodoc
abstract mixin class $IdentityStatus_ReadyCopyWith<$Res> implements $IdentityStatusCopyWith<$Res> {
  factory $IdentityStatus_ReadyCopyWith(IdentityStatus_Ready value, $Res Function(IdentityStatus_Ready) _then) = _$IdentityStatus_ReadyCopyWithImpl;
@useResult
$Res call({
 String endpointId
});




}
/// @nodoc
class _$IdentityStatus_ReadyCopyWithImpl<$Res>
    implements $IdentityStatus_ReadyCopyWith<$Res> {
  _$IdentityStatus_ReadyCopyWithImpl(this._self, this._then);

  final IdentityStatus_Ready _self;
  final $Res Function(IdentityStatus_Ready) _then;

/// Create a copy of IdentityStatus
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? endpointId = null,}) {
  return _then(IdentityStatus_Ready(
endpointId: null == endpointId ? _self.endpointId : endpointId // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class IdentityStatus_Missing extends IdentityStatus {
  const IdentityStatus_Missing(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is IdentityStatus_Missing);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'IdentityStatus.missing()';
}


}




/// @nodoc


class IdentityStatus_Corrupted extends IdentityStatus {
  const IdentityStatus_Corrupted({required this.message}): super._();
  

 final  String message;

/// Create a copy of IdentityStatus
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$IdentityStatus_CorruptedCopyWith<IdentityStatus_Corrupted> get copyWith => _$IdentityStatus_CorruptedCopyWithImpl<IdentityStatus_Corrupted>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is IdentityStatus_Corrupted&&(identical(other.message, message) || other.message == message));
}


@override
int get hashCode => Object.hash(runtimeType,message);

@override
String toString() {
  return 'IdentityStatus.corrupted(message: $message)';
}


}

/// @nodoc
abstract mixin class $IdentityStatus_CorruptedCopyWith<$Res> implements $IdentityStatusCopyWith<$Res> {
  factory $IdentityStatus_CorruptedCopyWith(IdentityStatus_Corrupted value, $Res Function(IdentityStatus_Corrupted) _then) = _$IdentityStatus_CorruptedCopyWithImpl;
@useResult
$Res call({
 String message
});




}
/// @nodoc
class _$IdentityStatus_CorruptedCopyWithImpl<$Res>
    implements $IdentityStatus_CorruptedCopyWith<$Res> {
  _$IdentityStatus_CorruptedCopyWithImpl(this._self, this._then);

  final IdentityStatus_Corrupted _self;
  final $Res Function(IdentityStatus_Corrupted) _then;

/// Create a copy of IdentityStatus
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? message = null,}) {
  return _then(IdentityStatus_Corrupted(
message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc
mixin _$NearbyEventDto {





@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is NearbyEventDto);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'NearbyEventDto()';
}


}

/// @nodoc
class $NearbyEventDtoCopyWith<$Res>  {
$NearbyEventDtoCopyWith(NearbyEventDto _, $Res Function(NearbyEventDto) __);
}


/// Adds pattern-matching-related methods to [NearbyEventDto].
extension NearbyEventDtoPatterns on NearbyEventDto {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( NearbyEventDto_Found value)?  found,TResult Function( NearbyEventDto_Lost value)?  lost,required TResult orElse(),}){
final _that = this;
switch (_that) {
case NearbyEventDto_Found() when found != null:
return found(_that);case NearbyEventDto_Lost() when lost != null:
return lost(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( NearbyEventDto_Found value)  found,required TResult Function( NearbyEventDto_Lost value)  lost,}){
final _that = this;
switch (_that) {
case NearbyEventDto_Found():
return found(_that);case NearbyEventDto_Lost():
return lost(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( NearbyEventDto_Found value)?  found,TResult? Function( NearbyEventDto_Lost value)?  lost,}){
final _that = this;
switch (_that) {
case NearbyEventDto_Found() when found != null:
return found(_that);case NearbyEventDto_Lost() when lost != null:
return lost(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( NearbyDeviceDto field0)?  found,TResult Function( String endpointId)?  lost,required TResult orElse(),}) {final _that = this;
switch (_that) {
case NearbyEventDto_Found() when found != null:
return found(_that.field0);case NearbyEventDto_Lost() when lost != null:
return lost(_that.endpointId);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( NearbyDeviceDto field0)  found,required TResult Function( String endpointId)  lost,}) {final _that = this;
switch (_that) {
case NearbyEventDto_Found():
return found(_that.field0);case NearbyEventDto_Lost():
return lost(_that.endpointId);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( NearbyDeviceDto field0)?  found,TResult? Function( String endpointId)?  lost,}) {final _that = this;
switch (_that) {
case NearbyEventDto_Found() when found != null:
return found(_that.field0);case NearbyEventDto_Lost() when lost != null:
return lost(_that.endpointId);case _:
  return null;

}
}

}

/// @nodoc


class NearbyEventDto_Found extends NearbyEventDto {
  const NearbyEventDto_Found(this.field0): super._();
  

 final  NearbyDeviceDto field0;

/// Create a copy of NearbyEventDto
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$NearbyEventDto_FoundCopyWith<NearbyEventDto_Found> get copyWith => _$NearbyEventDto_FoundCopyWithImpl<NearbyEventDto_Found>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is NearbyEventDto_Found&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode => Object.hash(runtimeType,field0);

@override
String toString() {
  return 'NearbyEventDto.found(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $NearbyEventDto_FoundCopyWith<$Res> implements $NearbyEventDtoCopyWith<$Res> {
  factory $NearbyEventDto_FoundCopyWith(NearbyEventDto_Found value, $Res Function(NearbyEventDto_Found) _then) = _$NearbyEventDto_FoundCopyWithImpl;
@useResult
$Res call({
 NearbyDeviceDto field0
});




}
/// @nodoc
class _$NearbyEventDto_FoundCopyWithImpl<$Res>
    implements $NearbyEventDto_FoundCopyWith<$Res> {
  _$NearbyEventDto_FoundCopyWithImpl(this._self, this._then);

  final NearbyEventDto_Found _self;
  final $Res Function(NearbyEventDto_Found) _then;

/// Create a copy of NearbyEventDto
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(NearbyEventDto_Found(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as NearbyDeviceDto,
  ));
}


}

/// @nodoc


class NearbyEventDto_Lost extends NearbyEventDto {
  const NearbyEventDto_Lost({required this.endpointId}): super._();
  

 final  String endpointId;

/// Create a copy of NearbyEventDto
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$NearbyEventDto_LostCopyWith<NearbyEventDto_Lost> get copyWith => _$NearbyEventDto_LostCopyWithImpl<NearbyEventDto_Lost>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is NearbyEventDto_Lost&&(identical(other.endpointId, endpointId) || other.endpointId == endpointId));
}


@override
int get hashCode => Object.hash(runtimeType,endpointId);

@override
String toString() {
  return 'NearbyEventDto.lost(endpointId: $endpointId)';
}


}

/// @nodoc
abstract mixin class $NearbyEventDto_LostCopyWith<$Res> implements $NearbyEventDtoCopyWith<$Res> {
  factory $NearbyEventDto_LostCopyWith(NearbyEventDto_Lost value, $Res Function(NearbyEventDto_Lost) _then) = _$NearbyEventDto_LostCopyWithImpl;
@useResult
$Res call({
 String endpointId
});




}
/// @nodoc
class _$NearbyEventDto_LostCopyWithImpl<$Res>
    implements $NearbyEventDto_LostCopyWith<$Res> {
  _$NearbyEventDto_LostCopyWithImpl(this._self, this._then);

  final NearbyEventDto_Lost _self;
  final $Res Function(NearbyEventDto_Lost) _then;

/// Create a copy of NearbyEventDto
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? endpointId = null,}) {
  return _then(NearbyEventDto_Lost(
endpointId: null == endpointId ? _self.endpointId : endpointId // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on
