/// Whether two titles with the same link come from the same source.
///
/// The link alone does not tell: it is often only a path, the same on
/// different sites. Nor does the source's name, which its languages share.
/// The name decides only when either side has no source id.
bool isSameSource({
  required int? sourceId,
  required String? source,
  required int? otherSourceId,
  required String? otherSource,
}) => sourceId != null && otherSourceId != null
    ? sourceId == otherSourceId
    : (source ?? '') == (otherSource ?? '');
