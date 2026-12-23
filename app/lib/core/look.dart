/// How the island is dressed. Only the pictures change: not one cell of the
/// player's ground and nothing that is owned. The first time it snows the two
/// winter recipes are learned (economy/festival_repo.dart).
enum IslandLook {
  none('none'),
  snowyChristmas('snowy_christmas');

  /// The word kept in the settings.
  final String key;
  const IslandLook(this.key);

  static IslandLook of(String? key) => values.firstWhere((l) => l.key == key, orElse: () => none);
}

const kSnowyName = '雪絨聖誕';
