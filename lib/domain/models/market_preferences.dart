import 'market_data.dart';

typedef AssetGroup = ({String symbol, DataOrigin origin});

typedef MarketFilters = ({CandleInterval interval, bool favoritesOnly});

class MarketPreferences {
  const MarketPreferences({
    this.favorites = const {},
    this.filters = (interval: CandleInterval.oneHour, favoritesOnly: false),
    this.panorama,
  });

  final Set<AssetGroup> favorites;
  final MarketFilters filters;
  final AssetGroup? panorama;
}
