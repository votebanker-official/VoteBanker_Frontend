class VoterSupportBooking {
  const VoterSupportBooking({
    required this.bookingId,
    required this.userId,
    required this.userName,
    required this.serviceName,
    required this.servicePriceInr,
    required this.bookingDate,
    required this.bookingStatus,
  });

  final String bookingId;
  final String userId;
  final String userName;
  final String serviceName;
  final int servicePriceInr;
  final DateTime bookingDate;
  final String bookingStatus;

  factory VoterSupportBooking.fromJson(Map<String, dynamic> json) {
    final bookingDate = DateTime.tryParse(
      json['bookingDate']?.toString() ?? '',
    );
    final price = json['servicePriceInr'];
    if (bookingDate == null || price is! num) {
      throw const FormatException('Invalid booking response');
    }

    return VoterSupportBooking(
      bookingId: _requiredString(json, 'bookingId'),
      userId: _requiredString(json, 'userId'),
      userName: _requiredString(json, 'userName'),
      serviceName: _requiredString(json, 'serviceName'),
      servicePriceInr: price.toInt(),
      bookingDate: bookingDate,
      bookingStatus: _requiredString(json, 'bookingStatus'),
    );
  }
}

String _requiredString(Map<String, dynamic> json, String field) {
  final value = json[field];
  if (value is! String || value.trim().isEmpty) {
    throw FormatException('Invalid booking response: $field');
  }
  return value.trim();
}
