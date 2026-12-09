class PageMeta {
  const PageMeta({
    required this.currentPage,
    required this.perPage,
    required this.total,
    required this.lastPage,
  });

  factory PageMeta.fromMap(Map<String, dynamic> map) => PageMeta(
    currentPage: map['current_page'] as int,
    perPage: map['per_page'] as int,
    total: map['total'] as int,
    lastPage: map['last_page'] as int,
  );

  final int currentPage;
  final int perPage;
  final int total;
  final int lastPage;

  bool get hasNextPage => currentPage < lastPage;

  Map<String, dynamic> toMap() => {
    'current_page': currentPage,
    'per_page': perPage,
    'total': total,
    'last_page': lastPage,
  };

  @override
  String toString() =>
      'PageMeta(currentPage: $currentPage, perPage: $perPage, total: $total, '
      'lastPage: $lastPage)';
}
