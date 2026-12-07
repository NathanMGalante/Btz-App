class AuthState {
  const AuthState({
    this.isLoading = false,
    this.errorMessage,
    this.shouldOfferBiometric = false,
  });

  final bool isLoading;
  final String? errorMessage;

  final bool shouldOfferBiometric;
}
