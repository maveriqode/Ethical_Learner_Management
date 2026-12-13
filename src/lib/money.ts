export function toMinorUnits(raw: string, label = "Amount", allowZero = false): number {
  const value = raw.trim();
  if (!/^\d{1,12}(?:\.\d{1,2})?$/.test(value)) {
    throw new Error(label + " must be a valid rupee amount with up to two decimal places.");
  }
  const [whole, fraction = ""] = value.split(".");
  const minor = Number(whole) * 100 + Number((fraction + "00").slice(0, 2));
  if (!Number.isSafeInteger(minor) || minor < 0 || (!allowZero && minor === 0)) {
    throw new Error(label + " is outside the supported amount range.");
  }
  return minor;
}

export function formatMoney(minor: unknown, currency: unknown = "INR"): string {
  if (minor === null || minor === undefined || minor === "") return "—";
  const amount = Number(minor);
  if (!Number.isFinite(amount)) return "—";
  const code = String(currency || "INR").toUpperCase();
  try {
    return new Intl.NumberFormat("en-IN", {
      style: "currency",
      currency: code,
      maximumFractionDigits: 2
    }).format(amount / 100);
  } catch {
    return (amount / 100).toFixed(2) + " " + code;
  }
}
