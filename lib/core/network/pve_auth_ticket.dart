class PveAuthTicket {
  final String ticket;
  final String csrfPreventionToken;
  final String username;
  final DateTime issuedAt;

  /// Proxmox VE tickets are valid for 2 hours; renew proactively after 100 min.
  static const Duration defaultTtl = Duration(minutes: 100);

  const PveAuthTicket({
    required this.ticket,
    required this.csrfPreventionToken,
    required this.username,
    required this.issuedAt,
  });

  bool get isExpired => DateTime.now().difference(issuedAt) >= defaultTtl;

  bool get isTfaChallenge => ticket.startsWith('PVE:!tfa!');

  factory PveAuthTicket.fromJson(Map<String, dynamic> json) {
    return PveAuthTicket(
      ticket: (json['ticket'] ?? '').toString(),
      csrfPreventionToken: (json['CSRFPreventionToken'] ?? '').toString(),
      username: (json['username'] ?? '').toString(),
      issuedAt: DateTime.now(),
    );
  }
}
