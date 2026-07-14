
/// Environment values the consuming app must supply — this module holds no
/// URLs, tokens, or branch identifiers of its own.
class NetworkConfig {
  final String baseUrl;
  final String branchToken;
  final String otpToken;
  final String branch;

  const NetworkConfig({
    required this.baseUrl,
    required this.branchToken,
    required this.otpToken,
    required this.branch,
  });
}
