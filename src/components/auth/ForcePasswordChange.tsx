/**
 * Passwords are managed on the hosted account page (Paramètres → compte), so the app no longer
 * forces an in-app password change. Kept as a mounted no-op so the root shell stays unchanged.
 */
export function ForcePasswordChange() {
  return null;
}
