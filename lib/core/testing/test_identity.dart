const automatedTestAccountPrefix = 'mixvy-e2e-';

bool isAutomatedTestIdentity({
  String? email,
  String? username,
  String? displayName,
  bool isTestAccount = false,
}) {
  if (isTestAccount) return true;
  return [email, username, displayName].any((value) {
    final normalized = value?.trim().toLowerCase() ?? '';
    return normalized.startsWith(automatedTestAccountPrefix);
  });
}
