class Merchant {
  const Merchant({
    required this.id,
    required this.slug,
    required this.name,
    required this.active,
    this.logoUrl,
    required this.stampNfcEnabled,
    required this.stampReceiptsEnabled,
    required this.city,
    required this.address,
    required this.latitude,
    required this.longitude,
    required this.products,
    required this.openingHours,
  });

  final String id;
  final String slug;
  final String name;
  final bool active;
  final String? logoUrl;
  final bool stampNfcEnabled;
  final bool stampReceiptsEnabled;
  final String city;
  final String address;
  final double latitude;
  final double longitude;
  final List<MerchantProduct> products;
  final List<MerchantOpeningHour> openingHours;

  factory Merchant.fromJson(Map<String, dynamic> json) {
    final location = json['location'] as Map<String, dynamic>?;
    final products = json['products'] as List<dynamic>? ?? const [];
    final openingHours = json['openingHours'] as List<dynamic>? ?? const [];
    return Merchant(
      id: json['id'] as String,
      slug: json['slug'] as String,
      name: json['name'] as String,
      active: json['active'] as bool? ?? true,
      logoUrl: json['logoUrl'] as String?,
      stampNfcEnabled: json['stampNfcEnabled'] as bool? ?? true,
      stampReceiptsEnabled: json['stampReceiptsEnabled'] as bool? ?? true,
      city: (location?['city'] as String?) ?? '',
      address: (location?['address'] as String?) ?? '',
      latitude: ((location?['latitude'] as num?) ?? 0).toDouble(),
      longitude: ((location?['longitude'] as num?) ?? 0).toDouble(),
      products: products
          .map((item) => MerchantProduct.fromJson(item as Map<String, dynamic>))
          .toList(growable: false),
      openingHours: openingHours
          .map(
            (item) =>
                MerchantOpeningHour.fromJson(item as Map<String, dynamic>),
          )
          .toList(growable: false),
    );
  }
}

class MerchantOpeningHour {
  const MerchantOpeningHour({
    required this.dayOfWeek,
    required this.closed,
    this.opensAt,
    this.closesAt,
  });

  final int dayOfWeek;
  final bool closed;
  final String? opensAt;
  final String? closesAt;

  factory MerchantOpeningHour.fromJson(Map<String, dynamic> json) {
    return MerchantOpeningHour(
      dayOfWeek: json['dayOfWeek'] as int? ?? 1,
      closed: json['closed'] as bool? ?? false,
      opensAt: json['opensAt'] as String?,
      closesAt: json['closesAt'] as String?,
    );
  }
}

class MerchantProduct {
  const MerchantProduct({
    required this.id,
    required this.slug,
    required this.name,
    required this.stampGoal,
    this.stampNfcEnabled = true,
    this.stampReceiptsEnabled = true,
    required this.active,
    required this.rewards,
  });

  final String id;
  final String slug;
  final String name;
  final int stampGoal;
  final bool stampNfcEnabled;
  final bool stampReceiptsEnabled;
  final bool active;
  final List<MerchantReward> rewards;

  factory MerchantProduct.fromJson(Map<String, dynamic> json) {
    final rewards = json['rewards'] as List<dynamic>? ?? const [];
    return MerchantProduct(
      id: json['id'] as String,
      slug: json['slug'] as String,
      name: json['name'] as String,
      stampGoal: json['stampGoal'] as int,
      stampNfcEnabled: json['stampNfcEnabled'] as bool? ?? true,
      stampReceiptsEnabled: json['stampReceiptsEnabled'] as bool? ?? true,
      active: json['active'] as bool? ?? true,
      rewards: rewards
          .map((item) => MerchantReward.fromJson(item as Map<String, dynamic>))
          .toList(growable: false),
    );
  }
}

class MerchantReward {
  const MerchantReward({
    required this.id,
    required this.title,
    required this.requiredStamps,
    required this.active,
    this.description,
  });

  final String id;
  final String title;
  final String? description;
  final int requiredStamps;
  final bool active;

  factory MerchantReward.fromJson(Map<String, dynamic> json) {
    return MerchantReward(
      id: json['id'] as String,
      title: json['title'] as String,
      description: json['description'] as String?,
      requiredStamps: json['requiredStamps'] as int,
      active: json['active'] as bool? ?? true,
    );
  }
}
