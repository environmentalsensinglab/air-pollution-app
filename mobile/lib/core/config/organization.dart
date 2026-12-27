// Who runs this app. The legal pages (privacy policy, terms, accessibility
// statement) print these details. They are set when the web or phone app is
// built, for example:
//
//   flutter build web --release \
//     --dart-define=ORG_NAME="Example University, Environmental Lab" \
//     --dart-define=CONTACT_EMAIL=airquality@example.ac.il \
//     --dart-define=POSTAL_ADDRESS="1 University Road, City" \
//     --dart-define=ACCESSIBILITY_COORDINATOR="Name Surname" \
//     --dart-define=ACCESSIBILITY_EMAIL=accessibility@example.ac.il \
//     --dart-define=LEGAL_VENUE="Tel Aviv"
//
// The name and contact email are needed: until they are set the pages show a
// clearly marked placeholder, so that an unfinished build cannot be mistaken
// for a finished one. The other details are optional and simply left out.

class OrganizationInfo {
  const OrganizationInfo({
    required this.name,
    required this.contactEmail,
    required this.postalAddress,
    required this.accessibilityCoordinator,
    required this.accessibilityEmail,
    required this.legalVenue,
  });

  final String name;
  final String contactEmail;
  final String postalAddress;
  final String accessibilityCoordinator;
  final String accessibilityEmail;
  final String legalVenue;

  /// True when the details the pages can't do without were provided.
  bool get isComplete => name.isNotEmpty && contactEmail.isNotEmpty;

  /// The build-time values; empty strings when not set.
  static const OrganizationInfo fromBuild = OrganizationInfo(
    name: String.fromEnvironment('ORG_NAME'),
    contactEmail: String.fromEnvironment('CONTACT_EMAIL'),
    postalAddress: String.fromEnvironment('POSTAL_ADDRESS'),
    accessibilityCoordinator: String.fromEnvironment('ACCESSIBILITY_COORDINATOR'),
    accessibilityEmail: String.fromEnvironment('ACCESSIBILITY_EMAIL'),
    legalVenue: String.fromEnvironment('LEGAL_VENUE'),
  );

  /// Returns [value], or a visible placeholder naming what is missing.
  static String orPlaceholder(String value, String placeholder) =>
      value.isEmpty ? '[$placeholder]' : value;
}
