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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( CompanionCommand_GetState value)?  getState,TResult Function( CompanionCommand_ListGames value)?  listGames,TResult Function( CompanionCommand_GetGameDetails value)?  getGameDetails,TResult Function( CompanionCommand_ToggleFavourite value)?  toggleFavourite,TResult Function( CompanionCommand_LaunchGame value)?  launchGame,TResult Function( CompanionCommand_StopGame value)?  stopGame,TResult Function( CompanionCommand_SetConsoleMode value)?  setConsoleMode,TResult Function( CompanionCommand_PadAction value)?  padAction,TResult Function( CompanionCommand_TypeText value)?  typeText,TResult Function( CompanionCommand_OpenView value)?  openView,TResult Function( CompanionCommand_SyncNow value)?  syncNow,TResult Function( CompanionCommand_PowerAction value)?  powerAction,TResult Function( CompanionCommand_RequestInstall value)?  requestInstall,TResult Function( CompanionCommand_PairStream value)?  pairStream,required TResult orElse(),}){
final _that = this;
switch (_that) {
case CompanionCommand_GetState() when getState != null:
return getState(_that);case CompanionCommand_ListGames() when listGames != null:
return listGames(_that);case CompanionCommand_GetGameDetails() when getGameDetails != null:
return getGameDetails(_that);case CompanionCommand_ToggleFavourite() when toggleFavourite != null:
return toggleFavourite(_that);case CompanionCommand_LaunchGame() when launchGame != null:
return launchGame(_that);case CompanionCommand_StopGame() when stopGame != null:
return stopGame(_that);case CompanionCommand_SetConsoleMode() when setConsoleMode != null:
return setConsoleMode(_that);case CompanionCommand_PadAction() when padAction != null:
return padAction(_that);case CompanionCommand_TypeText() when typeText != null:
return typeText(_that);case CompanionCommand_OpenView() when openView != null:
return openView(_that);case CompanionCommand_SyncNow() when syncNow != null:
return syncNow(_that);case CompanionCommand_PowerAction() when powerAction != null:
return powerAction(_that);case CompanionCommand_RequestInstall() when requestInstall != null:
return requestInstall(_that);case CompanionCommand_PairStream() when pairStream != null:
return pairStream(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( CompanionCommand_GetState value)  getState,required TResult Function( CompanionCommand_ListGames value)  listGames,required TResult Function( CompanionCommand_GetGameDetails value)  getGameDetails,required TResult Function( CompanionCommand_ToggleFavourite value)  toggleFavourite,required TResult Function( CompanionCommand_LaunchGame value)  launchGame,required TResult Function( CompanionCommand_StopGame value)  stopGame,required TResult Function( CompanionCommand_SetConsoleMode value)  setConsoleMode,required TResult Function( CompanionCommand_PadAction value)  padAction,required TResult Function( CompanionCommand_TypeText value)  typeText,required TResult Function( CompanionCommand_OpenView value)  openView,required TResult Function( CompanionCommand_SyncNow value)  syncNow,required TResult Function( CompanionCommand_PowerAction value)  powerAction,required TResult Function( CompanionCommand_RequestInstall value)  requestInstall,required TResult Function( CompanionCommand_PairStream value)  pairStream,}){
final _that = this;
switch (_that) {
case CompanionCommand_GetState():
return getState(_that);case CompanionCommand_ListGames():
return listGames(_that);case CompanionCommand_GetGameDetails():
return getGameDetails(_that);case CompanionCommand_ToggleFavourite():
return toggleFavourite(_that);case CompanionCommand_LaunchGame():
return launchGame(_that);case CompanionCommand_StopGame():
return stopGame(_that);case CompanionCommand_SetConsoleMode():
return setConsoleMode(_that);case CompanionCommand_PadAction():
return padAction(_that);case CompanionCommand_TypeText():
return typeText(_that);case CompanionCommand_OpenView():
return openView(_that);case CompanionCommand_SyncNow():
return syncNow(_that);case CompanionCommand_PowerAction():
return powerAction(_that);case CompanionCommand_RequestInstall():
return requestInstall(_that);case CompanionCommand_PairStream():
return pairStream(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( CompanionCommand_GetState value)?  getState,TResult? Function( CompanionCommand_ListGames value)?  listGames,TResult? Function( CompanionCommand_GetGameDetails value)?  getGameDetails,TResult? Function( CompanionCommand_ToggleFavourite value)?  toggleFavourite,TResult? Function( CompanionCommand_LaunchGame value)?  launchGame,TResult? Function( CompanionCommand_StopGame value)?  stopGame,TResult? Function( CompanionCommand_SetConsoleMode value)?  setConsoleMode,TResult? Function( CompanionCommand_PadAction value)?  padAction,TResult? Function( CompanionCommand_TypeText value)?  typeText,TResult? Function( CompanionCommand_OpenView value)?  openView,TResult? Function( CompanionCommand_SyncNow value)?  syncNow,TResult? Function( CompanionCommand_PowerAction value)?  powerAction,TResult? Function( CompanionCommand_RequestInstall value)?  requestInstall,TResult? Function( CompanionCommand_PairStream value)?  pairStream,}){
final _that = this;
switch (_that) {
case CompanionCommand_GetState() when getState != null:
return getState(_that);case CompanionCommand_ListGames() when listGames != null:
return listGames(_that);case CompanionCommand_GetGameDetails() when getGameDetails != null:
return getGameDetails(_that);case CompanionCommand_ToggleFavourite() when toggleFavourite != null:
return toggleFavourite(_that);case CompanionCommand_LaunchGame() when launchGame != null:
return launchGame(_that);case CompanionCommand_StopGame() when stopGame != null:
return stopGame(_that);case CompanionCommand_SetConsoleMode() when setConsoleMode != null:
return setConsoleMode(_that);case CompanionCommand_PadAction() when padAction != null:
return padAction(_that);case CompanionCommand_TypeText() when typeText != null:
return typeText(_that);case CompanionCommand_OpenView() when openView != null:
return openView(_that);case CompanionCommand_SyncNow() when syncNow != null:
return syncNow(_that);case CompanionCommand_PowerAction() when powerAction != null:
return powerAction(_that);case CompanionCommand_RequestInstall() when requestInstall != null:
return requestInstall(_that);case CompanionCommand_PairStream() when pairStream != null:
return pairStream(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  getState,TResult Function( int offset,  int limit)?  listGames,TResult Function( String gameId)?  getGameDetails,TResult Function( String gameId)?  toggleFavourite,TResult Function( String gameId,  String? releaseId)?  launchGame,TResult Function( String? gameId)?  stopGame,TResult Function( bool enabled)?  setConsoleMode,TResult Function( String action)?  padAction,TResult Function( String text,  bool submit)?  typeText,TResult Function( String route)?  openView,TResult Function()?  syncNow,TResult Function( PowerAction action)?  powerAction,TResult Function( String url)?  requestInstall,TResult Function( String code)?  pairStream,required TResult orElse(),}) {final _that = this;
switch (_that) {
case CompanionCommand_GetState() when getState != null:
return getState();case CompanionCommand_ListGames() when listGames != null:
return listGames(_that.offset,_that.limit);case CompanionCommand_GetGameDetails() when getGameDetails != null:
return getGameDetails(_that.gameId);case CompanionCommand_ToggleFavourite() when toggleFavourite != null:
return toggleFavourite(_that.gameId);case CompanionCommand_LaunchGame() when launchGame != null:
return launchGame(_that.gameId,_that.releaseId);case CompanionCommand_StopGame() when stopGame != null:
return stopGame(_that.gameId);case CompanionCommand_SetConsoleMode() when setConsoleMode != null:
return setConsoleMode(_that.enabled);case CompanionCommand_PadAction() when padAction != null:
return padAction(_that.action);case CompanionCommand_TypeText() when typeText != null:
return typeText(_that.text,_that.submit);case CompanionCommand_OpenView() when openView != null:
return openView(_that.route);case CompanionCommand_SyncNow() when syncNow != null:
return syncNow();case CompanionCommand_PowerAction() when powerAction != null:
return powerAction(_that.action);case CompanionCommand_RequestInstall() when requestInstall != null:
return requestInstall(_that.url);case CompanionCommand_PairStream() when pairStream != null:
return pairStream(_that.code);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  getState,required TResult Function( int offset,  int limit)  listGames,required TResult Function( String gameId)  getGameDetails,required TResult Function( String gameId)  toggleFavourite,required TResult Function( String gameId,  String? releaseId)  launchGame,required TResult Function( String? gameId)  stopGame,required TResult Function( bool enabled)  setConsoleMode,required TResult Function( String action)  padAction,required TResult Function( String text,  bool submit)  typeText,required TResult Function( String route)  openView,required TResult Function()  syncNow,required TResult Function( PowerAction action)  powerAction,required TResult Function( String url)  requestInstall,required TResult Function( String code)  pairStream,}) {final _that = this;
switch (_that) {
case CompanionCommand_GetState():
return getState();case CompanionCommand_ListGames():
return listGames(_that.offset,_that.limit);case CompanionCommand_GetGameDetails():
return getGameDetails(_that.gameId);case CompanionCommand_ToggleFavourite():
return toggleFavourite(_that.gameId);case CompanionCommand_LaunchGame():
return launchGame(_that.gameId,_that.releaseId);case CompanionCommand_StopGame():
return stopGame(_that.gameId);case CompanionCommand_SetConsoleMode():
return setConsoleMode(_that.enabled);case CompanionCommand_PadAction():
return padAction(_that.action);case CompanionCommand_TypeText():
return typeText(_that.text,_that.submit);case CompanionCommand_OpenView():
return openView(_that.route);case CompanionCommand_SyncNow():
return syncNow();case CompanionCommand_PowerAction():
return powerAction(_that.action);case CompanionCommand_RequestInstall():
return requestInstall(_that.url);case CompanionCommand_PairStream():
return pairStream(_that.code);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  getState,TResult? Function( int offset,  int limit)?  listGames,TResult? Function( String gameId)?  getGameDetails,TResult? Function( String gameId)?  toggleFavourite,TResult? Function( String gameId,  String? releaseId)?  launchGame,TResult? Function( String? gameId)?  stopGame,TResult? Function( bool enabled)?  setConsoleMode,TResult? Function( String action)?  padAction,TResult? Function( String text,  bool submit)?  typeText,TResult? Function( String route)?  openView,TResult? Function()?  syncNow,TResult? Function( PowerAction action)?  powerAction,TResult? Function( String url)?  requestInstall,TResult? Function( String code)?  pairStream,}) {final _that = this;
switch (_that) {
case CompanionCommand_GetState() when getState != null:
return getState();case CompanionCommand_ListGames() when listGames != null:
return listGames(_that.offset,_that.limit);case CompanionCommand_GetGameDetails() when getGameDetails != null:
return getGameDetails(_that.gameId);case CompanionCommand_ToggleFavourite() when toggleFavourite != null:
return toggleFavourite(_that.gameId);case CompanionCommand_LaunchGame() when launchGame != null:
return launchGame(_that.gameId,_that.releaseId);case CompanionCommand_StopGame() when stopGame != null:
return stopGame(_that.gameId);case CompanionCommand_SetConsoleMode() when setConsoleMode != null:
return setConsoleMode(_that.enabled);case CompanionCommand_PadAction() when padAction != null:
return padAction(_that.action);case CompanionCommand_TypeText() when typeText != null:
return typeText(_that.text,_that.submit);case CompanionCommand_OpenView() when openView != null:
return openView(_that.route);case CompanionCommand_SyncNow() when syncNow != null:
return syncNow();case CompanionCommand_PowerAction() when powerAction != null:
return powerAction(_that.action);case CompanionCommand_RequestInstall() when requestInstall != null:
return requestInstall(_that.url);case CompanionCommand_PairStream() when pairStream != null:
return pairStream(_that.code);case _:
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


class CompanionCommand_GetGameDetails extends CompanionCommand {
  const CompanionCommand_GetGameDetails({required this.gameId}): super._();
  

 final  String gameId;

/// Create a copy of CompanionCommand
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CompanionCommand_GetGameDetailsCopyWith<CompanionCommand_GetGameDetails> get copyWith => _$CompanionCommand_GetGameDetailsCopyWithImpl<CompanionCommand_GetGameDetails>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CompanionCommand_GetGameDetails&&(identical(other.gameId, gameId) || other.gameId == gameId));
}


@override
int get hashCode => Object.hash(runtimeType,gameId);

@override
String toString() {
  return 'CompanionCommand.getGameDetails(gameId: $gameId)';
}


}

/// @nodoc
abstract mixin class $CompanionCommand_GetGameDetailsCopyWith<$Res> implements $CompanionCommandCopyWith<$Res> {
  factory $CompanionCommand_GetGameDetailsCopyWith(CompanionCommand_GetGameDetails value, $Res Function(CompanionCommand_GetGameDetails) _then) = _$CompanionCommand_GetGameDetailsCopyWithImpl;
@useResult
$Res call({
 String gameId
});




}
/// @nodoc
class _$CompanionCommand_GetGameDetailsCopyWithImpl<$Res>
    implements $CompanionCommand_GetGameDetailsCopyWith<$Res> {
  _$CompanionCommand_GetGameDetailsCopyWithImpl(this._self, this._then);

  final CompanionCommand_GetGameDetails _self;
  final $Res Function(CompanionCommand_GetGameDetails) _then;

/// Create a copy of CompanionCommand
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? gameId = null,}) {
  return _then(CompanionCommand_GetGameDetails(
gameId: null == gameId ? _self.gameId : gameId // ignore: cast_nullable_to_non_nullable
as String,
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
  const CompanionCommand_LaunchGame({required this.gameId, this.releaseId}): super._();
  

 final  String gameId;
 final  String? releaseId;

/// Create a copy of CompanionCommand
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CompanionCommand_LaunchGameCopyWith<CompanionCommand_LaunchGame> get copyWith => _$CompanionCommand_LaunchGameCopyWithImpl<CompanionCommand_LaunchGame>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CompanionCommand_LaunchGame&&(identical(other.gameId, gameId) || other.gameId == gameId)&&(identical(other.releaseId, releaseId) || other.releaseId == releaseId));
}


@override
int get hashCode => Object.hash(runtimeType,gameId,releaseId);

@override
String toString() {
  return 'CompanionCommand.launchGame(gameId: $gameId, releaseId: $releaseId)';
}


}

/// @nodoc
abstract mixin class $CompanionCommand_LaunchGameCopyWith<$Res> implements $CompanionCommandCopyWith<$Res> {
  factory $CompanionCommand_LaunchGameCopyWith(CompanionCommand_LaunchGame value, $Res Function(CompanionCommand_LaunchGame) _then) = _$CompanionCommand_LaunchGameCopyWithImpl;
@useResult
$Res call({
 String gameId, String? releaseId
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
@pragma('vm:prefer-inline') $Res call({Object? gameId = null,Object? releaseId = freezed,}) {
  return _then(CompanionCommand_LaunchGame(
gameId: null == gameId ? _self.gameId : gameId // ignore: cast_nullable_to_non_nullable
as String,releaseId: freezed == releaseId ? _self.releaseId : releaseId // ignore: cast_nullable_to_non_nullable
as String?,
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


class CompanionCommand_TypeText extends CompanionCommand {
  const CompanionCommand_TypeText({required this.text, required this.submit}): super._();
  

 final  String text;
 final  bool submit;

/// Create a copy of CompanionCommand
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CompanionCommand_TypeTextCopyWith<CompanionCommand_TypeText> get copyWith => _$CompanionCommand_TypeTextCopyWithImpl<CompanionCommand_TypeText>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CompanionCommand_TypeText&&(identical(other.text, text) || other.text == text)&&(identical(other.submit, submit) || other.submit == submit));
}


@override
int get hashCode => Object.hash(runtimeType,text,submit);

@override
String toString() {
  return 'CompanionCommand.typeText(text: $text, submit: $submit)';
}


}

/// @nodoc
abstract mixin class $CompanionCommand_TypeTextCopyWith<$Res> implements $CompanionCommandCopyWith<$Res> {
  factory $CompanionCommand_TypeTextCopyWith(CompanionCommand_TypeText value, $Res Function(CompanionCommand_TypeText) _then) = _$CompanionCommand_TypeTextCopyWithImpl;
@useResult
$Res call({
 String text, bool submit
});




}
/// @nodoc
class _$CompanionCommand_TypeTextCopyWithImpl<$Res>
    implements $CompanionCommand_TypeTextCopyWith<$Res> {
  _$CompanionCommand_TypeTextCopyWithImpl(this._self, this._then);

  final CompanionCommand_TypeText _self;
  final $Res Function(CompanionCommand_TypeText) _then;

/// Create a copy of CompanionCommand
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? text = null,Object? submit = null,}) {
  return _then(CompanionCommand_TypeText(
text: null == text ? _self.text : text // ignore: cast_nullable_to_non_nullable
as String,submit: null == submit ? _self.submit : submit // ignore: cast_nullable_to_non_nullable
as bool,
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




/// @nodoc


class CompanionCommand_PowerAction extends CompanionCommand {
  const CompanionCommand_PowerAction({required this.action}): super._();
  

 final  PowerAction action;

/// Create a copy of CompanionCommand
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CompanionCommand_PowerActionCopyWith<CompanionCommand_PowerAction> get copyWith => _$CompanionCommand_PowerActionCopyWithImpl<CompanionCommand_PowerAction>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CompanionCommand_PowerAction&&(identical(other.action, action) || other.action == action));
}


@override
int get hashCode => Object.hash(runtimeType,action);

@override
String toString() {
  return 'CompanionCommand.powerAction(action: $action)';
}


}

/// @nodoc
abstract mixin class $CompanionCommand_PowerActionCopyWith<$Res> implements $CompanionCommandCopyWith<$Res> {
  factory $CompanionCommand_PowerActionCopyWith(CompanionCommand_PowerAction value, $Res Function(CompanionCommand_PowerAction) _then) = _$CompanionCommand_PowerActionCopyWithImpl;
@useResult
$Res call({
 PowerAction action
});




}
/// @nodoc
class _$CompanionCommand_PowerActionCopyWithImpl<$Res>
    implements $CompanionCommand_PowerActionCopyWith<$Res> {
  _$CompanionCommand_PowerActionCopyWithImpl(this._self, this._then);

  final CompanionCommand_PowerAction _self;
  final $Res Function(CompanionCommand_PowerAction) _then;

/// Create a copy of CompanionCommand
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? action = null,}) {
  return _then(CompanionCommand_PowerAction(
action: null == action ? _self.action : action // ignore: cast_nullable_to_non_nullable
as PowerAction,
  ));
}


}

/// @nodoc


class CompanionCommand_RequestInstall extends CompanionCommand {
  const CompanionCommand_RequestInstall({required this.url}): super._();
  

 final  String url;

/// Create a copy of CompanionCommand
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CompanionCommand_RequestInstallCopyWith<CompanionCommand_RequestInstall> get copyWith => _$CompanionCommand_RequestInstallCopyWithImpl<CompanionCommand_RequestInstall>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CompanionCommand_RequestInstall&&(identical(other.url, url) || other.url == url));
}


@override
int get hashCode => Object.hash(runtimeType,url);

@override
String toString() {
  return 'CompanionCommand.requestInstall(url: $url)';
}


}

/// @nodoc
abstract mixin class $CompanionCommand_RequestInstallCopyWith<$Res> implements $CompanionCommandCopyWith<$Res> {
  factory $CompanionCommand_RequestInstallCopyWith(CompanionCommand_RequestInstall value, $Res Function(CompanionCommand_RequestInstall) _then) = _$CompanionCommand_RequestInstallCopyWithImpl;
@useResult
$Res call({
 String url
});




}
/// @nodoc
class _$CompanionCommand_RequestInstallCopyWithImpl<$Res>
    implements $CompanionCommand_RequestInstallCopyWith<$Res> {
  _$CompanionCommand_RequestInstallCopyWithImpl(this._self, this._then);

  final CompanionCommand_RequestInstall _self;
  final $Res Function(CompanionCommand_RequestInstall) _then;

/// Create a copy of CompanionCommand
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? url = null,}) {
  return _then(CompanionCommand_RequestInstall(
url: null == url ? _self.url : url // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class CompanionCommand_PairStream extends CompanionCommand {
  const CompanionCommand_PairStream({required this.code}): super._();
  

 final  String code;

/// Create a copy of CompanionCommand
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CompanionCommand_PairStreamCopyWith<CompanionCommand_PairStream> get copyWith => _$CompanionCommand_PairStreamCopyWithImpl<CompanionCommand_PairStream>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CompanionCommand_PairStream&&(identical(other.code, code) || other.code == code));
}


@override
int get hashCode => Object.hash(runtimeType,code);

@override
String toString() {
  return 'CompanionCommand.pairStream(code: $code)';
}


}

/// @nodoc
abstract mixin class $CompanionCommand_PairStreamCopyWith<$Res> implements $CompanionCommandCopyWith<$Res> {
  factory $CompanionCommand_PairStreamCopyWith(CompanionCommand_PairStream value, $Res Function(CompanionCommand_PairStream) _then) = _$CompanionCommand_PairStreamCopyWithImpl;
@useResult
$Res call({
 String code
});




}
/// @nodoc
class _$CompanionCommand_PairStreamCopyWithImpl<$Res>
    implements $CompanionCommand_PairStreamCopyWith<$Res> {
  _$CompanionCommand_PairStreamCopyWithImpl(this._self, this._then);

  final CompanionCommand_PairStream _self;
  final $Res Function(CompanionCommand_PairStream) _then;

/// Create a copy of CompanionCommand
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? code = null,}) {
  return _then(CompanionCommand_PairStream(
code: null == code ? _self.code : code // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc
mixin _$CompanionEvent {





@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CompanionEvent);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'CompanionEvent()';
}


}

/// @nodoc
class $CompanionEventCopyWith<$Res>  {
$CompanionEventCopyWith(CompanionEvent _, $Res Function(CompanionEvent) __);
}


/// Adds pattern-matching-related methods to [CompanionEvent].
extension CompanionEventPatterns on CompanionEvent {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( CompanionEvent_State value)?  state,TResult Function( CompanionEvent_Games value)?  games,TResult Function( CompanionEvent_GameDetails value)?  gameDetails,TResult Function( CompanionEvent_CommandResult value)?  commandResult,required TResult orElse(),}){
final _that = this;
switch (_that) {
case CompanionEvent_State() when state != null:
return state(_that);case CompanionEvent_Games() when games != null:
return games(_that);case CompanionEvent_GameDetails() when gameDetails != null:
return gameDetails(_that);case CompanionEvent_CommandResult() when commandResult != null:
return commandResult(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( CompanionEvent_State value)  state,required TResult Function( CompanionEvent_Games value)  games,required TResult Function( CompanionEvent_GameDetails value)  gameDetails,required TResult Function( CompanionEvent_CommandResult value)  commandResult,}){
final _that = this;
switch (_that) {
case CompanionEvent_State():
return state(_that);case CompanionEvent_Games():
return games(_that);case CompanionEvent_GameDetails():
return gameDetails(_that);case CompanionEvent_CommandResult():
return commandResult(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( CompanionEvent_State value)?  state,TResult? Function( CompanionEvent_Games value)?  games,TResult? Function( CompanionEvent_GameDetails value)?  gameDetails,TResult? Function( CompanionEvent_CommandResult value)?  commandResult,}){
final _that = this;
switch (_that) {
case CompanionEvent_State() when state != null:
return state(_that);case CompanionEvent_Games() when games != null:
return games(_that);case CompanionEvent_GameDetails() when gameDetails != null:
return gameDetails(_that);case CompanionEvent_CommandResult() when commandResult != null:
return commandResult(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( InstanceState field0)?  state,TResult Function( List<CompanionGame> games,  BigInt total)?  games,TResult Function( GameDetailsPayload field0)?  gameDetails,TResult Function( bool ok,  String? message,  String? code,  String? requestId)?  commandResult,required TResult orElse(),}) {final _that = this;
switch (_that) {
case CompanionEvent_State() when state != null:
return state(_that.field0);case CompanionEvent_Games() when games != null:
return games(_that.games,_that.total);case CompanionEvent_GameDetails() when gameDetails != null:
return gameDetails(_that.field0);case CompanionEvent_CommandResult() when commandResult != null:
return commandResult(_that.ok,_that.message,_that.code,_that.requestId);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( InstanceState field0)  state,required TResult Function( List<CompanionGame> games,  BigInt total)  games,required TResult Function( GameDetailsPayload field0)  gameDetails,required TResult Function( bool ok,  String? message,  String? code,  String? requestId)  commandResult,}) {final _that = this;
switch (_that) {
case CompanionEvent_State():
return state(_that.field0);case CompanionEvent_Games():
return games(_that.games,_that.total);case CompanionEvent_GameDetails():
return gameDetails(_that.field0);case CompanionEvent_CommandResult():
return commandResult(_that.ok,_that.message,_that.code,_that.requestId);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( InstanceState field0)?  state,TResult? Function( List<CompanionGame> games,  BigInt total)?  games,TResult? Function( GameDetailsPayload field0)?  gameDetails,TResult? Function( bool ok,  String? message,  String? code,  String? requestId)?  commandResult,}) {final _that = this;
switch (_that) {
case CompanionEvent_State() when state != null:
return state(_that.field0);case CompanionEvent_Games() when games != null:
return games(_that.games,_that.total);case CompanionEvent_GameDetails() when gameDetails != null:
return gameDetails(_that.field0);case CompanionEvent_CommandResult() when commandResult != null:
return commandResult(_that.ok,_that.message,_that.code,_that.requestId);case _:
  return null;

}
}

}

/// @nodoc


class CompanionEvent_State extends CompanionEvent {
  const CompanionEvent_State(this.field0): super._();
  

 final  InstanceState field0;

/// Create a copy of CompanionEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CompanionEvent_StateCopyWith<CompanionEvent_State> get copyWith => _$CompanionEvent_StateCopyWithImpl<CompanionEvent_State>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CompanionEvent_State&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode => Object.hash(runtimeType,field0);

@override
String toString() {
  return 'CompanionEvent.state(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $CompanionEvent_StateCopyWith<$Res> implements $CompanionEventCopyWith<$Res> {
  factory $CompanionEvent_StateCopyWith(CompanionEvent_State value, $Res Function(CompanionEvent_State) _then) = _$CompanionEvent_StateCopyWithImpl;
@useResult
$Res call({
 InstanceState field0
});




}
/// @nodoc
class _$CompanionEvent_StateCopyWithImpl<$Res>
    implements $CompanionEvent_StateCopyWith<$Res> {
  _$CompanionEvent_StateCopyWithImpl(this._self, this._then);

  final CompanionEvent_State _self;
  final $Res Function(CompanionEvent_State) _then;

/// Create a copy of CompanionEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(CompanionEvent_State(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as InstanceState,
  ));
}


}

/// @nodoc


class CompanionEvent_Games extends CompanionEvent {
  const CompanionEvent_Games({required final  List<CompanionGame> games, required this.total}): _games = games,super._();
  

 final  List<CompanionGame> _games;
 List<CompanionGame> get games {
  if (_games is EqualUnmodifiableListView) return _games;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_games);
}

 final  BigInt total;

/// Create a copy of CompanionEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CompanionEvent_GamesCopyWith<CompanionEvent_Games> get copyWith => _$CompanionEvent_GamesCopyWithImpl<CompanionEvent_Games>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CompanionEvent_Games&&const DeepCollectionEquality().equals(other._games, _games)&&(identical(other.total, total) || other.total == total));
}


@override
int get hashCode => Object.hash(runtimeType,const DeepCollectionEquality().hash(_games),total);

@override
String toString() {
  return 'CompanionEvent.games(games: $games, total: $total)';
}


}

/// @nodoc
abstract mixin class $CompanionEvent_GamesCopyWith<$Res> implements $CompanionEventCopyWith<$Res> {
  factory $CompanionEvent_GamesCopyWith(CompanionEvent_Games value, $Res Function(CompanionEvent_Games) _then) = _$CompanionEvent_GamesCopyWithImpl;
@useResult
$Res call({
 List<CompanionGame> games, BigInt total
});




}
/// @nodoc
class _$CompanionEvent_GamesCopyWithImpl<$Res>
    implements $CompanionEvent_GamesCopyWith<$Res> {
  _$CompanionEvent_GamesCopyWithImpl(this._self, this._then);

  final CompanionEvent_Games _self;
  final $Res Function(CompanionEvent_Games) _then;

/// Create a copy of CompanionEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? games = null,Object? total = null,}) {
  return _then(CompanionEvent_Games(
games: null == games ? _self._games : games // ignore: cast_nullable_to_non_nullable
as List<CompanionGame>,total: null == total ? _self.total : total // ignore: cast_nullable_to_non_nullable
as BigInt,
  ));
}


}

/// @nodoc


class CompanionEvent_GameDetails extends CompanionEvent {
  const CompanionEvent_GameDetails(this.field0): super._();
  

 final  GameDetailsPayload field0;

/// Create a copy of CompanionEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CompanionEvent_GameDetailsCopyWith<CompanionEvent_GameDetails> get copyWith => _$CompanionEvent_GameDetailsCopyWithImpl<CompanionEvent_GameDetails>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CompanionEvent_GameDetails&&(identical(other.field0, field0) || other.field0 == field0));
}


@override
int get hashCode => Object.hash(runtimeType,field0);

@override
String toString() {
  return 'CompanionEvent.gameDetails(field0: $field0)';
}


}

/// @nodoc
abstract mixin class $CompanionEvent_GameDetailsCopyWith<$Res> implements $CompanionEventCopyWith<$Res> {
  factory $CompanionEvent_GameDetailsCopyWith(CompanionEvent_GameDetails value, $Res Function(CompanionEvent_GameDetails) _then) = _$CompanionEvent_GameDetailsCopyWithImpl;
@useResult
$Res call({
 GameDetailsPayload field0
});




}
/// @nodoc
class _$CompanionEvent_GameDetailsCopyWithImpl<$Res>
    implements $CompanionEvent_GameDetailsCopyWith<$Res> {
  _$CompanionEvent_GameDetailsCopyWithImpl(this._self, this._then);

  final CompanionEvent_GameDetails _self;
  final $Res Function(CompanionEvent_GameDetails) _then;

/// Create a copy of CompanionEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? field0 = null,}) {
  return _then(CompanionEvent_GameDetails(
null == field0 ? _self.field0 : field0 // ignore: cast_nullable_to_non_nullable
as GameDetailsPayload,
  ));
}


}

/// @nodoc


class CompanionEvent_CommandResult extends CompanionEvent {
  const CompanionEvent_CommandResult({required this.ok, this.message, this.code, this.requestId}): super._();
  

 final  bool ok;
 final  String? message;
/// Why the command was refused (one of [`result_code`]), when the
/// host says.
 final  String? code;
/// The host's install request a `RequestInstall` queued.
 final  String? requestId;

/// Create a copy of CompanionEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CompanionEvent_CommandResultCopyWith<CompanionEvent_CommandResult> get copyWith => _$CompanionEvent_CommandResultCopyWithImpl<CompanionEvent_CommandResult>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CompanionEvent_CommandResult&&(identical(other.ok, ok) || other.ok == ok)&&(identical(other.message, message) || other.message == message)&&(identical(other.code, code) || other.code == code)&&(identical(other.requestId, requestId) || other.requestId == requestId));
}


@override
int get hashCode => Object.hash(runtimeType,ok,message,code,requestId);

@override
String toString() {
  return 'CompanionEvent.commandResult(ok: $ok, message: $message, code: $code, requestId: $requestId)';
}


}

/// @nodoc
abstract mixin class $CompanionEvent_CommandResultCopyWith<$Res> implements $CompanionEventCopyWith<$Res> {
  factory $CompanionEvent_CommandResultCopyWith(CompanionEvent_CommandResult value, $Res Function(CompanionEvent_CommandResult) _then) = _$CompanionEvent_CommandResultCopyWithImpl;
@useResult
$Res call({
 bool ok, String? message, String? code, String? requestId
});




}
/// @nodoc
class _$CompanionEvent_CommandResultCopyWithImpl<$Res>
    implements $CompanionEvent_CommandResultCopyWith<$Res> {
  _$CompanionEvent_CommandResultCopyWithImpl(this._self, this._then);

  final CompanionEvent_CommandResult _self;
  final $Res Function(CompanionEvent_CommandResult) _then;

/// Create a copy of CompanionEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? ok = null,Object? message = freezed,Object? code = freezed,Object? requestId = freezed,}) {
  return _then(CompanionEvent_CommandResult(
ok: null == ok ? _self.ok : ok // ignore: cast_nullable_to_non_nullable
as bool,message: freezed == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String?,code: freezed == code ? _self.code : code // ignore: cast_nullable_to_non_nullable
as String?,requestId: freezed == requestId ? _self.requestId : requestId // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

// dart format on
