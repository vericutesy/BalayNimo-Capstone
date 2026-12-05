/// Single source of UI text (English only). To add Filipino later, convert this
/// class to an ARB/`flutter gen-l10n` setup; call sites already go through here.
class AppStrings {
  const AppStrings._();

  static const appName = 'BalayNimo';
  static const tagline = 'Find your next home, with a 360° look first.';

  // Auth
  static const login = 'Log in';
  static const register = 'Create account';
  static const logout = 'Log out';
  static const email = 'Email';
  static const password = 'Password';
  static const confirmPassword = 'Confirm password';
  static const fullName = 'Full name';
  static const phone = 'Mobile number';
  static const iAmA = 'I am a';
  static const tenant = 'Tenant';
  static const landlord = 'Landlord';
  static const admin = 'Admin';
  static const noAccount = "Don't have an account? Register";
  static const haveAccount = 'Already have an account? Log in';
  static const forgotPassword = 'Forgot password?';
  static const resetSent = 'Password reset email sent.';

  // Validation
  static const required = 'This field is required';
  static const invalidEmail = 'Enter a valid email address';
  static const invalidPhone = 'Enter a valid PH mobile number (e.g. 09171234567)';
  static const passwordShort = 'Use at least 8 characters with a letter and a number';
  static const passwordMismatch = 'Passwords do not match';

  // Verification
  static const verification = 'Identity verification';
  static const verified = 'Verified';
  static const unverified = 'Not verified';
  static const pending = 'Under review';
  static const rejected = 'Rejected';
  static const governmentId = 'Government-issued ID';
  static const selfie = 'Selfie holding your ID';
  static const ownershipProof = 'Proof of ownership / business permit';
  static const submitForReview = 'Submit for review';

  // Profile
  static const editProfile = 'Edit profile';
  static const save = 'Save';
  static const emergencyContact = 'Emergency contact';
  static const contactName = 'Contact name';
  static const relationship = 'Relationship';
  static const city = 'City / Municipality';
  static const barangay = 'Barangay';

  // Admin
  static const userVerification = 'User verification';
  static const userManagement = 'User management';
  static const approve = 'Approve';
  static const reject = 'Reject';
  static const rejectReason = 'Reason for rejection';
  static const suspend = 'Suspend';
  static const reactivate = 'Reactivate';

  // Generic
  static const cancel = 'Cancel';
  static const retry = 'Retry';
  static const nothingHere = 'Nothing here yet';
  static const accountSuspended =
      'Your account is suspended. Please contact support.';
  static const genericError = 'Something went wrong. Please try again.';
}
