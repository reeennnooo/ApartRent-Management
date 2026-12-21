import 'apartment_unit.dart';

class UnitSummaryCounts {
  const UnitSummaryCounts({
    required this.total,
    required this.occupied,
    required this.vacant,
  });

  final int total;
  final int occupied;
  final int vacant;

  double get occupancyRate => total == 0 ? 0 : (occupied / total) * 100;
}

abstract class UnitRepository {
  Future<List<ApartmentUnit>> getUnits({
    String? tower,
    int? floor,
    UnitStatus? status,
    String? searchQuery,
  });

  Future<List<String>> getDistinctTowers();
  Future<List<int>> getDistinctFloors({String? tower});
  Future<UnitSummaryCounts> getCounts();
  Future<ApartmentUnit?> getById(String id);
  Future<void> upsertUnit(ApartmentUnit unit);
  Future<void> deleteUnit(String id);
}
