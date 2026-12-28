import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/eval/interface.dart';
import 'package:mangayomi/eval/model/filter.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/services/isolate_service.dart';

class _Service extends Fake implements ExtensionService {
  _Service(this.source);

  @override
  Source source;

  @override
  FilterList getFilterList() => FilterList(['default']);
}

/// Global search has no filters to pass, and extensions read theirs by
/// position.
void main() {
  List<dynamic> filtersFor(SourceCodeLanguage language, List<dynamic> given) =>
      searchFilters(_Service(Source()..sourceCodeLanguage = language), given);

  test('a search without filters gets the defaults of the source', () {
    expect(filtersFor(SourceCodeLanguage.javascript, const []), ['default']);
    expect(filtersFor(SourceCodeLanguage.dart, const []), ['default']);
  });

  test('chosen filters are kept', () {
    expect(filtersFor(SourceCodeLanguage.javascript, ['mine']), ['mine']);
  });

  test('the Mihon server fills in its own defaults', () {
    expect(filtersFor(SourceCodeLanguage.mihon, const []), isEmpty);
  });
}
