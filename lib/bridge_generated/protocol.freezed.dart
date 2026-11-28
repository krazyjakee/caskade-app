// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'protocol.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$CompanionCommand {





@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CompanionCommand);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'CompanionCommand()';
}


}

/// @nodoc
class $CompanionCommandCopyWith<$Res>  {
$CompanionCommandCopyWith(CompanionCommand _, $Res Function(CompanionCommand) __);
}


/// Adds pattern-matching-related methods to [CompanionCommand].
extension CompanionCommandPatterns on CompanionCommand {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( CompanionCommand_GetState value)?  getState,TResult Function( CompanionCommand_ListGames value)?  listGames,TResult Function( CompanionCommand_ToggleFavourite value)?  toggleFavourite,TResult Function( CompanionCommand_LaunchGame value)?  launchGame,TResult Function( CompanionCommand_StopGame value)?  stopGame,TResult Function( CompanionCommand_SetConsoleMode value)?  setConsoleMode,TResult Function( CompanionCommand_PadAction value)?  padAction,TResult Function( CompanionCommand_OpenView value)?  openView,TResult Function( CompanionCommand_SyncNow value)?  syncNow,required TResult orElse(),}){
final _that = this;
switch (_that) {
case CompanionCommand_GetState() when getState != null:
return getState(_that);case CompanionCommand_ListGames() when listGames != null:
return listGames(_that);case CompanionCommand_ToggleFavourite() when toggleFavourite != null:
return toggleFavourite(_that);case CompanionCommand_LaunchGame() when launchGame != null:
return launchGame(_that);case CompanionCommand_StopGame() when stopGame != null:
return stopGame(_that);case CompanionCommand_SetConsoleMode() when setConsoleMode != null:
return setConsoleMode(_that);case CompanionCommand_PadAction() when padAction != null:
return padAction(_that);case CompanionCommand_OpenView() when openView != null:
return openView(_that);case CompanionCommand_SyncNow() when syncNow != null:
return syncNow(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( CompanionCommand_GetState value)  getState,required TResult Function( CompanionCommand_ListGames value)  listGames,required TResult Function( CompanionCommand_ToggleFavourite value)  toggleFavourite,required TResult Function( CompanionCommand_LaunchGame value)  launchGame,required TResult Function( CompanionCommand_StopGame value)  stopGame,required TResult Function( CompanionCommand_SetConsoleMode value)  setConsoleMode,required TResult Function( CompanionCommand_PadAction value)  padAction,required TResult Function( CompanionCommand_OpenView value)  openView,required TResult Function( CompanionCommand_SyncNow value)  syncNow,}){
final _that = this;
switch (_that) {
case CompanionCommand_GetState():
return getState(_that);case CompanionCommand_ListGames():
return listGames(_that);case CompanionCommand_ToggleFavourite():
return toggleFavourite(_that);case CompanionCommand_LaunchGame():
return launchGame(_that);case CompanionCommand_StopGame():
return stopGame(_that);case CompanionCommand_SetConsoleMode():
return setConsoleMode(_that);case CompanionCommand_PadAction():
return padAction(_that);case CompanionCommand_OpenView():
return openView(_that);case CompanionCommand_SyncNow():
return syncNow(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( CompanionCommand_GetState value)?  getState,TResult? Function( CompanionCommand_ListGames value)?  listGames,TResult? Function( CompanionCommand_ToggleFavourite value)?  toggleFavourite,TResult? Function( CompanionCommand_LaunchGame value)?  launchGame,TResult? Function( CompanionCommand_StopGame value)?  stopGame,TResult? Function( CompanionCommand_SetConsoleMode value)?  setConsoleMode,TResult? Function( CompanionCommand_PadAction value)?  padAction,TResult? Function( CompanionCommand_OpenView value)?  openView,TResult? Function( CompanionCommand_SyncNow value)?  syncNow,}){
final _that = this;
switch (_that) {
case CompanionCommand_GetState() when getState != null:
return getState(_that);case CompanionCommand_ListGames() when listGames != null:
return listGames(_that);case CompanionCommand_ToggleFavourite() when toggleFavourite != null:
return toggleFavourite(_that);case CompanionCommand_LaunchGame() when launchGame != null:
return launchGame(_that);case CompanionCommand_StopGame() when stopGame != null:
return stopGame(_that);case CompanionCommand_SetConsoleMode() when setConsoleMode != null:
return setConsoleMode(_that);case CompanionCommand_PadAction() when padAction != null:
return padAction(_that);case CompanionCommand_OpenView() when openView != null:
return openView(_that);case CompanionCommand_SyncNow() when syncNow != null:
return syncNow(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  getState,TResult Function( int offset,  int limit)?  listGames,TResult Function( String gameId)?  toggleFavourite,TResult Function( String gameId)?  launchGame,TResult Function( String? gameId)?  stopGame,TResult Function( bool enabled)?  setConsoleMode,TResult Function( String action)?  padAction,TResult Function( String route)?  openView,TResult Function()?  syncNow,required TResult orElse(),}) {final _that = this;
switch (_that) {
case CompanionCommand_GetState() when getState != null:
return getState();case CompanionCommand_ListGames() when listGames != null:
return listGames(_that.offset,_that.limit);case CompanionCommand_ToggleFavourite() when toggleFavourite != null:
return toggleFavourite(_that.gameId);case CompanionCommand_LaunchGame() when launchGame != null:
return launchGame(_that.gameId);case CompanionCommand_StopGame() when stopGame != null:
return stopGame(_that.gameId);case CompanionCommand_SetConsoleMode() when setConsoleMode != null:
return setConsoleMode(_that.enabled);case CompanionCommand_PadAction() when padAction != null:
return padAction(_that.action);case CompanionCommand_OpenView() when openView != null:
return openView(_that.route);case CompanionCommand_SyncNow() when syncNow != null:
return syncNow();case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  getState,required TResult Function( int offset,  int limit)  listGames,required TResult Function( String gameId)  toggleFavourite,required TResult Function( String gameId)  launchGame,required TResult Function( String? gameId)  stopGame,required TResult Function( bool enabled)  setConsoleMode,required TResult Function( String action)  padAction,required TResult Function( String route)  openView,required TResult Function()  syncNow,}) {final _that = this;
switch (_that) {
case CompanionCommand_GetState():
return getState();case CompanionCommand_ListGames():
return listGames(_that.offset,_that.limit);case CompanionCommand_ToggleFavourite():
return toggleFavourite(_that.gameId);case CompanionCommand_LaunchGame():
return launchGame(_that.gameId);case CompanionCommand_StopGame():
return stopGame(_that.gameId);case CompanionCommand_SetConsoleMode():
return setConsoleMode(_that.enabled);case CompanionCommand_PadAction():
return padAction(_that.action);case CompanionCommand_OpenView():
return openView(_that.route);case CompanionCommand_SyncNow():
return syncNow();}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  getState,TResult? Function( int offset,  int limit)?  listGames,TResult? Function( String gameId)?  toggleFavourite,TResult? Function( String gameId)?  launchGame,TResult? Function( String? gameId)?  stopGame,TResult? Function( bool enabled)?  setConsoleMode,TResult? Function( String action)?  padAction,TResult? Function( String route)?  openView,TResult? Function()?  syncNow,}) {final _that = this;
switch (_that) {
case CompanionCommand_GetState() when getState != null:
return getState();case CompanionCommand_ListGames() when listGames != null:
return listGames(_that.offset,_that.limit);case CompanionCommand_ToggleFavourite() when toggleFavourite != null:
return toggleFavourite(_that.gameId);case CompanionCommand_LaunchGame() when launchGame != null:
return launchGame(_that.gameId);case CompanionCommand_StopGame() when stopGame != null:
return stopGame(_that.gameId);case CompanionCommand_SetConsoleMode() when setConsoleMode != null:
return setConsoleMode(_that.enabled);case CompanionCommand_PadAction() when padAction != null:
return padAction(_that.action);case CompanionCommand_OpenView() when openView != null:
return openView(_that.route);case CompanionCommand_SyncNow() when syncNow != null:
return syncNow();case _:
  return null;

}
}

}

/// @nodoc


class CompanionCommand_GetState extends CompanionCommand {
  const CompanionCommand_GetState(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CompanionCommand_GetState);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'CompanionCommand.getState()';
}


}




/// @nodoc


class CompanionCommand_ListGames extends CompanionCommand {
  const CompanionCommand_ListGames({required this.offset, required this.limit}): super._();
  

 final  int offset;
 final  int limit;

/// Create a copy of CompanionCommand
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CompanionCommand_ListGamesCopyWith<CompanionCommand_ListGames> get copyWith => _$CompanionCommand_ListGamesCopyWithImpl<CompanionCommand_ListGames>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CompanionCommand_ListGames&&(identical(other.offset, offset) || other.offset == offset)&&(identical(other.limit, limit) || other.limit == limit));
}


@override
int get hashCode => Object.hash(runtimeType,offset,limit);

@override
String toString() {
  return 'CompanionCommand.listGames(offset: $offset, limit: $limit)';
}


}

/// @nodoc
abstract mixin class $CompanionCommand_ListGamesCopyWith<$Res> implements $CompanionCommandCopyWith<$Res> {
  factory $CompanionCommand_ListGamesCopyWith(CompanionCommand_ListGames value, $Res Function(CompanionCommand_ListGames) _then) = _$CompanionCommand_ListGamesCopyWithImpl;
@useResult
$Res call({
 int offset, int limit
});




}
/// @nodoc
class _$CompanionCommand_ListGamesCopyWithImpl<$Res>
    implements $CompanionCommand_ListGamesCopyWith<$Res> {
  _$CompanionCommand_ListGamesCopyWithImpl(this._self, this._then);

  final CompanionCommand_ListGames _self;
  final $Res Function(CompanionCommand_ListGames) _then;

/// Create a copy of CompanionCommand
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? offset = null,Object? limit = null,}) {
  return _then(CompanionCommand_ListGames(
offset: null == offset ? _self.offset : offset // ignore: cast_nullable_to_non_nullable
as int,limit: null == limit ? _self.limit : limit // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

/// @nodoc


class CompanionCommand_ToggleFavourite extends CompanionCommand {
  const CompanionCommand_ToggleFavourite({required this.gameId}): super._();
  

 final  String gameId;

/// Create a copy of CompanionCommand
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CompanionCommand_ToggleFavouriteCopyWith<CompanionCommand_ToggleFavourite> get copyWith => _$CompanionCommand_ToggleFavouriteCopyWithImpl<CompanionCommand_ToggleFavourite>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CompanionCommand_ToggleFavourite&&(identical(other.gameId, gameId) || other.gameId == gameId));
}


@override
int get hashCode => Object.hash(runtimeType,gameId);

@override
String toString() {
  return 'CompanionCommand.toggleFavourite(gameId: $gameId)';
}


}

/// @nodoc
abstract mixin class $CompanionCommand_ToggleFavouriteCopyWith<$Res> implements $CompanionCommandCopyWith<$Res> {
  factory $CompanionCommand_ToggleFavouriteCopyWith(CompanionCommand_ToggleFavourite value, $Res Function(CompanionCommand_ToggleFavourite) _then) = _$CompanionCommand_ToggleFavouriteCopyWithImpl;
@useResult
$Res call({
 String gameId
});




}
/// @nodoc
class _$CompanionCommand_ToggleFavouriteCopyWithImpl<$Res>
    implements $CompanionCommand_ToggleFavouriteCopyWith<$Res> {
  _$CompanionCommand_ToggleFavouriteCopyWithImpl(this._self, this._then);

  final CompanionCommand_ToggleFavourite _self;
  final $Res Function(CompanionCommand_ToggleFavourite) _then;

/// Create a copy of CompanionCommand
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? gameId = null,}) {
  return _then(CompanionCommand_ToggleFavourite(
gameId: null == gameId ? _self.gameId : gameId // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class CompanionCommand_LaunchGame extends CompanionCommand {
  const CompanionCommand_LaunchGame({required this.gameId}): super._();
  

 final  String gameId;

/// Create a copy of CompanionCommand
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CompanionCommand_LaunchGameCopyWith<CompanionCommand_LaunchGame> get copyWith => _$CompanionCommand_LaunchGameCopyWithImpl<CompanionCommand_LaunchGame>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CompanionCommand_LaunchGame&&(identical(other.gameId, gameId) || other.gameId == gameId));
}


@override
int get hashCode => Object.hash(runtimeType,gameId);

@override
String toString() {
  return 'CompanionCommand.launchGame(gameId: $gameId)';
}


}

/// @nodoc
abstract mixin class $CompanionCommand_LaunchGameCopyWith<$Res> implements $CompanionCommandCopyWith<$Res> {
  factory $CompanionCommand_LaunchGameCopyWith(CompanionCommand_LaunchGame value, $Res Function(CompanionCommand_LaunchGame) _then) = _$CompanionCommand_LaunchGameCopyWithImpl;
@useResult
$Res call({
 String gameId
});




}
/// @nodoc
class _$CompanionCommand_LaunchGameCopyWithImpl<$Res>
    implements $CompanionCommand_LaunchGameCopyWith<$Res> {
  _$CompanionCommand_LaunchGameCopyWithImpl(this._self, this._then);

  final CompanionCommand_LaunchGame _self;
  final $Res Function(CompanionCommand_LaunchGame) _then;

/// Create a copy of CompanionCommand
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? gameId = null,}) {
  return _then(CompanionCommand_LaunchGame(
gameId: null == gameId ? _self.gameId : gameId // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class CompanionCommand_StopGame extends CompanionCommand {
  const CompanionCommand_StopGame({this.gameId}): super._();
  

 final  String? gameId;

/// Create a copy of CompanionCommand
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CompanionCommand_StopGameCopyWith<CompanionCommand_StopGame> get copyWith => _$CompanionCommand_StopGameCopyWithImpl<CompanionCommand_StopGame>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CompanionCommand_StopGame&&(identical(other.gameId, gameId) || other.gameId == gameId));
}


@override
int get hashCode => Object.hash(runtimeType,gameId);

@override
String toString() {
  return 'CompanionCommand.stopGame(gameId: $gameId)';
}


}

/// @nodoc
abstract mixin class $CompanionCommand_StopGameCopyWith<$Res> implements $CompanionCommandCopyWith<$Res> {
  factory $CompanionCommand_StopGameCopyWith(CompanionCommand_StopGame value, $Res Function(CompanionCommand_StopGame) _then) = _$CompanionCommand_StopGameCopyWithImpl;
@useResult
$Res call({
 String? gameId
});




}
/// @nodoc
class _$CompanionCommand_StopGameCopyWithImpl<$Res>
    implements $CompanionCommand_StopGameCopyWith<$Res> {
  _$CompanionCommand_StopGameCopyWithImpl(this._self, this._then);

  final CompanionCommand_StopGame _self;
  final $Res Function(CompanionCommand_StopGame) _then;

/// Create a copy of CompanionCommand
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? gameId = freezed,}) {
  return _then(CompanionCommand_StopGame(
gameId: freezed == gameId ? _self.gameId : gameId // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

/// @nodoc


class CompanionCommand_SetConsoleMode extends CompanionCommand {
  const CompanionCommand_SetConsoleMode({required this.enabled}): super._();
  

 final  bool enabled;

/// Create a copy of CompanionCommand
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CompanionCommand_SetConsoleModeCopyWith<CompanionCommand_SetConsoleMode> get copyWith => _$CompanionCommand_SetConsoleModeCopyWithImpl<CompanionCommand_SetConsoleMode>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CompanionCommand_SetConsoleMode&&(identical(other.enabled, enabled) || other.enabled == enabled));
}


@override
int get hashCode => Object.hash(runtimeType,enabled);

@override
String toString() {
  return 'CompanionCommand.setConsoleMode(enabled: $enabled)';
}


}

/// @nodoc
abstract mixin class $CompanionCommand_SetConsoleModeCopyWith<$Res> implements $CompanionCommandCopyWith<$Res> {
  factory $CompanionCommand_SetConsoleModeCopyWith(CompanionCommand_SetConsoleMode value, $Res Function(CompanionCommand_SetConsoleMode) _then) = _$CompanionCommand_SetConsoleModeCopyWithImpl;
@useResult
$Res call({
 bool enabled
});




}
/// @nodoc
class _$CompanionCommand_SetConsoleModeCopyWithImpl<$Res>
    implements $CompanionCommand_SetConsoleModeCopyWith<$Res> {
  _$CompanionCommand_SetConsoleModeCopyWithImpl(this._self, this._then);

  final CompanionCommand_SetConsoleMode _self;
  final $Res Function(CompanionCommand_SetConsoleMode) _then;

/// Create a copy of CompanionCommand
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? enabled = null,}) {
  return _then(CompanionCommand_SetConsoleMode(
enabled: null == enabled ? _self.enabled : enabled // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

/// @nodoc


class CompanionCommand_PadAction extends CompanionCommand {
  const CompanionCommand_PadAction({required this.action}): super._();
  

 final  String action;

/// Create a copy of CompanionCommand
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CompanionCommand_PadActionCopyWith<CompanionCommand_PadAction> get copyWith => _$CompanionCommand_PadActionCopyWithImpl<CompanionCommand_PadAction>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CompanionCommand_PadAction&&(identical(other.action, action) || other.action == action));
}


@override
int get hashCode => Object.hash(runtimeType,action);

@override
String toString() {
  return 'CompanionCommand.padAction(action: $action)';
}


}

/// @nodoc
abstract mixin class $CompanionCommand_PadActionCopyWith<$Res> implements $CompanionCommandCopyWith<$Res> {
  factory $CompanionCommand_PadActionCopyWith(CompanionCommand_PadAction value, $Res Function(CompanionCommand_PadAction) _then) = _$CompanionCommand_PadActionCopyWithImpl;
@useResult
$Res call({
 String action
});




}
/// @nodoc
class _$CompanionCommand_PadActionCopyWithImpl<$Res>
    implements $CompanionCommand_PadActionCopyWith<$Res> {
  _$CompanionCommand_PadActionCopyWithImpl(this._self, this._then);

  final CompanionCommand_PadAction _self;
  final $Res Function(CompanionCommand_PadAction) _then;

/// Create a copy of CompanionCommand
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? action = null,}) {
  return _then(CompanionCommand_PadAction(
action: null == action ? _self.action : action // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class CompanionCommand_OpenView extends CompanionCommand {
  const CompanionCommand_OpenView({required this.route}): super._();
  

 final  String route;

/// Create a copy of CompanionCommand
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CompanionCommand_OpenViewCopyWith<CompanionCommand_OpenView> get copyWith => _$CompanionCommand_OpenViewCopyWithImpl<CompanionCommand_OpenView>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CompanionCommand_OpenView&&(identical(other.route, route) || other.route == route));
}


@override
int get hashCode => Object.hash(runtimeType,route);

@override
String toString() {
  return 'CompanionCommand.openView(route: $route)';
}


}

/// @nodoc
abstract mixin class $CompanionCommand_OpenViewCopyWith<$Res> implements $CompanionCommandCopyWith<$Res> {
  factory $CompanionCommand_OpenViewCopyWith(CompanionCommand_OpenView value, $Res Function(CompanionCommand_OpenView) _then) = _$CompanionCommand_OpenViewCopyWithImpl;
@useResult
$Res call({
 String route
});




}
/// @nodoc
class _$CompanionCommand_OpenViewCopyWithImpl<$Res>
    implements $CompanionCommand_OpenViewCopyWith<$Res> {
  _$CompanionCommand_OpenViewCopyWithImpl(this._self, this._then);

  final CompanionCommand_OpenView _self;
  final $Res Function(CompanionCommand_OpenView) _then;

/// Create a copy of CompanionCommand
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? route = null,}) {
  return _then(CompanionCommand_OpenView(
route: null == route ? _self.route : route // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class CompanionCommand_SyncNow extends CompanionCommand {
  const CompanionCommand_SyncNow(): super._();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CompanionCommand_SyncNow);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'CompanionCommand.syncNow()';
}


}




// dart format on
