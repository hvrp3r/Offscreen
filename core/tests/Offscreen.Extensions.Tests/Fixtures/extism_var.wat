(module
  (import "extism:host/env" "alloc" (func $alloc (param i64) (result i64)))
  (import "extism:host/env" "var_set" (func $var_set (param i64 i64)))
  (func (export "run") (result i32)
    (call $var_set (call $alloc (i64.const 1)) (call $alloc (i64.const 1)))
    (i32.const 0))
  (func (export "ping") (result i32)
    (i32.const 0)))
