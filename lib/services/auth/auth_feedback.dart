const resetFeedback = 'If registered, check your email for a reset link.';

String authFeedback(String code, {bool reset = false}) {
  switch (code.replaceFirst('auth/', '')) {
    case 'email-already-in-use':
    case 'email-exists':
      return 'This email is already registered. Go back to sign in or use Forgot password?';
    case 'invalid-email':
      return 'Enter a valid email address.';
    case 'weak-password':
    case 'password-does-not-meet-requirements':
      return 'Choose a stronger password with at least 8 characters.';
    case 'network-request-failed':
      return 'Check your internet connection and try again.';
    case 'too-many-requests':
      return 'Too many attempts. Wait a while before trying again.';
    case 'user-not-found':
    case 'wrong-password':
    case 'invalid-credential':
    case 'invalid-login-credentials':
      return reset
          ? resetFeedback
          : 'Check your email and password, or use Forgot password?';
    case 'operation-not-allowed':
      return 'Email sign-in is unavailable. Please contact support.';
    default:
      return 'Could not complete this request. Try again later.';
  }
}
