import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:hacki/utils/domain_filter.dart';

part 'filter_state.dart';

class FilterCubit extends Cubit<FilterState> {
  FilterCubit({PreferenceRepository? preferenceRepository})
    : _preferenceRepository =
          preferenceRepository ?? locator.get<PreferenceRepository>(),
      super(FilterState.init()) {
    init();
  }

  final PreferenceRepository _preferenceRepository;

  Future<void> init() async {
    final List<List<String>> filters = await Future.wait(<Future<List<String>>>[
      _preferenceRepository.filterKeywords,
      _preferenceRepository.filterDomains,
    ]);
    if (isClosed) return;
    emit(
      state.copyWith(
        keywords: filters[0].toSet(),
        domains: filters[1]
            .map(DomainFilter.normalize)
            .whereType<String>()
            .toSet(),
      ),
    );
  }

  void addKeyword(String keyword) {
    final Set<String> updated = Set<String>.from(state.keywords)..add(keyword);
    emit(state.copyWith(keywords: updated));
    _preferenceRepository.updateFilterKeywords(updated.toList(growable: false));
  }

  void removeKeyword(String keyword) {
    final Set<String> updated = Set<String>.from(state.keywords)
      ..remove(keyword);
    emit(state.copyWith(keywords: updated));
    _preferenceRepository.updateFilterKeywords(updated.toList(growable: false));
  }

  /// Adds a bare domain or HTTP(S) URL and returns whether it was valid.
  bool addDomain(String input) {
    final String? domain = DomainFilter.normalize(input);
    if (domain == null) return false;

    final Set<String> updated = Set<String>.from(state.domains)..add(domain);
    emit(state.copyWith(domains: updated));
    _preferenceRepository.updateFilterDomains(updated.toList(growable: false));
    return true;
  }

  void removeDomain(String domain) {
    final Set<String> updated = Set<String>.from(state.domains)..remove(domain);
    emit(state.copyWith(domains: updated));
    _preferenceRepository.updateFilterDomains(updated.toList(growable: false));
  }
}
