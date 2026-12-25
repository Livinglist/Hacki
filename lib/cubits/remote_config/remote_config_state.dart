part of 'remote_config_cubit.dart';

final class RemoteConfigState extends HnSelectors with Equatable {
  RemoteConfigState({
    required Map<String, dynamic> data,
    bool requireComplete = false,
  }) : super.fromJson(data, requireComplete: requireComplete);

  const RemoteConfigState.init();

  @override
  List<Object?> get props => <Object?>[data];
}
