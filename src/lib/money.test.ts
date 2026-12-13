import { describe, expect, it } from "vitest";
import { formatMoney, toMinorUnits } from "./money";

describe("rupee amount helpers", () => {
  it("converts whole and decimal rupee values to integer paise", () => {
    expect(toMinorUnits("100")).toBe(10000);
    expect(toMinorUnits("1.2")).toBe(120);
    expect(toMinorUnits("0.01")).toBe(1);
    expect(toMinorUnits("19.99")).toBe(1999);
  });

  it("allows zero only when the caller explicitly permits it", () => {
    expect(toMinorUnits("0", "Tax", true)).toBe(0);
    expect(() => toMinorUnits("0")).toThrow();
  });

  it("rejects negative, malformed and over-precision amounts", () => {
    for (const value of ["-1", "1.234", "1,000", "1e3", "", "  "]) {
      expect(() => toMinorUnits(value)).toThrow();
    }
  });

  it("rejects values outside the safe integer range", () => {
    expect(() => toMinorUnits("999999999999.99")).toThrow();
  });

  it("formats paise as a currency amount", () => {
    expect(formatMoney(12345, "INR")).toContain("123.45");
    expect(formatMoney(null)).toBe("—");
  });
});
