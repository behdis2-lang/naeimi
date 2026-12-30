import { assertEquals } from "jsr:@std/assert@1.0.14";
import { isIdempotencyKey, isRecord, isUuid, parseJsonObject } from "../_shared/validation.ts";

Deno.test("accepts a valid UUID and rejects malformed values", () => {
  assertEquals(isUuid("550e8400-e29b-41d4-a716-446655440000"), true);
  assertEquals(isUuid("not-a-uuid"), false);
});

Deno.test("idempotency keys are bounded and restricted", () => {
  assertEquals(isIdempotencyKey("order:customer:000001"), true);
  assertEquals(isIdempotencyKey("short"), false);
  assertEquals(isIdempotencyKey("bad key with spaces"), false);
});

Deno.test("JSON parser accepts objects only", () => {
  assertEquals(isRecord({ a: 1 }), true);
  assertEquals(parseJsonObject('{"quantity":2}'), { quantity: 2 });
  assertEquals(parseJsonObject("[]"), null);
  assertEquals(parseJsonObject("{"), null);
});
