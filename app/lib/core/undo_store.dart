/// Where the data as it was before an import is kept, so it can be taken back.
abstract class UndoStore {
  /// The newest copy, or null.
  Future<String?> read();

  /// Keeps [json] as the newest copy; throws when it can not be kept safely.
  Future<void> write(String json);

  /// Forgets the newest copy again (the import it was made for failed).
  Future<void> discard();
}
