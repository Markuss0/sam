class Merchant {
  const Merchant({
    required this.id,
    required this.name,
    required this.city,
    required this.address,
    required this.latitude,
    required this.longitude,
  });

  final String id;
  final String name;
  final String city;
  final String address;
  final double latitude;
  final double longitude;

  factory Merchant.fromJson(Map<String, dynamic> json) {
    final location = json['location'] as Map<String, dynamic>?;
    return Merchant(
      id: json['id'] as String,
      name: json['name'] as String,
      city: (location?['city'] as String?) ?? '',
      address: (location?['address'] as String?) ?? '',
      latitude: ((location?['latitude'] as num?) ?? 0).toDouble(),
      longitude: ((location?['longitude'] as num?) ?? 0).toDouble(),
    );
  }
}
