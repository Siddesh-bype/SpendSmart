/// Participant names were never validated, so a group restored from an older
/// backup (or a legacy record) can carry a blank one.
///
/// These two helpers are the only place that rule lives: a blank name renders
/// a placeholder instead of an empty label, and `''[0]` can never be indexed
/// during build.
String participantDisplayName(String? name) {
  final trimmed = name?.trim() ?? '';
  return trimmed.isEmpty ? 'Unknown' : trimmed;
}

/// First character of [name] for an avatar badge, or `?` when there is nothing
/// to show.
String participantInitial(String? name) {
  final trimmed = name?.trim() ?? '';
  return trimmed.isEmpty ? '?' : trimmed[0].toUpperCase();
}
