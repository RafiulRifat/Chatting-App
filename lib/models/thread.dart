String threadId(String a, String b) {
  if (a.isEmpty || b.isEmpty || a == b) {
    throw ArgumentError('Two distinct IDs required');
  }
  return ([a, b]..sort()).join('_');
}

String? validatedText(String value) {
  final s = value.trim();
  return s.isEmpty || s.length > 2000 ? null : s;
}

bool hasUnread(String? sender, String me, String? latest, String? seen) =>
    sender != null && sender != me && latest != null && latest != seen;
