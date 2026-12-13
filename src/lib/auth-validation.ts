export function validateEmail(value: string): string | null {
  const email = value.trim();
  if (!email) return "Enter your email address.";
  if (email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return "Enter a valid email address.";
  return null;
}

export function validatePassword(value: string): string | null {
  if (!value) return "Enter your password.";
  if (value.length < 8) return "Use at least 8 characters.";
  return null;
}

export function validateLoginPassword(value: string): string | null {
  return value ? null : "Enter your password.";
}

export function validatePasswordConfirmation(password: string, confirmation: string): string | null {
  const validation = validatePassword(password);
  if (validation) return validation;
  if (password !== confirmation) return "The passwords do not match.";
  return null;
}

export function validateLoginId(value: string): string | null {
  const loginId = value.trim().toUpperCase();
  if (!loginId) return "Enter your Admin ID.";
  if (!/^EL-[A-F0-9]{12}$/.test(loginId)) return "Enter a valid Admin ID.";
  return null;
}
