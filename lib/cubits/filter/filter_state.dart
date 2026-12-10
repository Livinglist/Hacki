part of 'filter_cubit.dart';

class FilterState extends Equatable {
  const FilterState({required this.keywords, this.domains = const <String>{}});

  FilterState.init() : keywords = <String>{}, domains = <String>{};

  final Set<String> keywords;
  final Set<String> domains;

  FilterState copyWith({Set<String>? keywords, Set<String>? domains}) {
    return FilterState(
      keywords: keywords ?? this.keywords,
      domains: domains ?? this.domains,
    );
  }

  bool filtersUrl(String url) => DomainFilter.matches(url, domains);

  @override
  List<Object?> get props => <Object?>[keywords, domains];
}
