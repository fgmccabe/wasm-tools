;; RUN: wast --assert default --snapshot tests/snapshots % -f reified-fibers

;; A fiber type refers to a function type `[t1*] -> [t2*]`, where `t1*` are the
;; resume parameters and `t2*` are both the suspend types and the return types.
;; This follows the V8 reified-fibers CL rather than the explainer; see
;; `docs/reified-fibers-design.md` in the wasmtime tree, section 3.1.
(module
  (type $sig (func (param i32) (result i32)))
  (type $F (fiber $sig))

  ;; entry function: [(ref $F) tp* t1*] -> [t2*]
  (func $gen (param $self (ref $F)) (param $start i32) (param $arg i32) (result i32)
    (local $i i32)
    (local.set $i (local.get $start))
    (loop $l
      ;; `fiber.suspend` takes the fiber reference on *top* of the suspend
      ;; values, and yields the resume arguments.
      (drop (fiber.suspend $F (local.get $i) (local.get $self)))
      (local.set $i (i32.add (local.get $i) (i32.const 1)))
      (br_if $l (i32.lt_s (local.get $i) (i32.const 5)))
    )
    (i32.const -1)
  )

  (func (export "run") (result i32)
    (local $f (ref null $F))
    ;; `fiber.new` pops only the prefix arguments `tp*`.
    (local.set $f (fiber.new $F $gen (i32.const 0)))
    (block $suspended (result i32)
      ;; `fiber.resume` takes the fiber reference *below* the resume arguments.
      ;; The branch target is the suspend path, the fall-through the return
      ;; path; both carry `t2*`.
      (local.get $f)
      (i32.const 7)
      (fiber.resume $F $suspended)
    )
  )
)

;; `nofiber` is the bottom of the fiber hierarchy.
(module
  (type $sig (func))
  (type $F (fiber $sig))
  (func (param $f (ref null $F)))
  (func (export "null") (call 0 (ref.null nofiber)))
)

;; `fiber.resume_throw` throws a tag into the fiber; it pops the tag's
;; parameters above the fiber reference and, like `fiber.resume`, delivers
;; `t2*` on both the branch and the fall-through.
(module
  (type $sig (func (param i32) (result i32)))
  (type $F (fiber $sig))
  (tag $e (param i32))
  (func $g (param (ref $F)) (param i32) (result i32) (i32.const 0))
  (func (export "throw") (result i32)
    (local $f (ref null $F))
    (local.set $f (fiber.new $F $g))
    (block $s (result i32)
      (local.get $f)
      (i32.const 99)
      (fiber.resume_throw $F $e $s)
    )
  )
)

;; --- Validation -----------------------------------------------------------

(assert_invalid
  (module
    (type $s (struct))
    (type $F (fiber $s)))
  "fiber type must refer to a signature index")

(assert_invalid
  (module
    (type $sig (func (param i32) (result i32)))
    (type $F (fiber $sig))
    (func $bad (result i32) (i32.const 0))
    (func (result i32) (fiber.new $F $bad) (drop) (i32.const 0)))
  "fiber function must take at least one argument (the fiber)")

(assert_invalid
  (module
    (type $sig (func (param i32) (result i32)))
    (type $F (fiber $sig))
    (func $bad (param i32) (param i32) (result i32) (i32.const 0))
    (func (result i32) (fiber.new $F $bad) (drop) (i32.const 0)))
  "first argument of fiber function must be a fiber ref of the correct type")

(assert_invalid
  (module
    (type $sig (func (param i32) (result i32)))
    (type $F (fiber $sig))
    (func $bad (param (ref $F)) (param i32) (result i64) (i64.const 0))
    (func (result i32) (fiber.new $F $bad) (drop) (i32.const 0)))
  "fiber function return types must match fiber return types")

(assert_invalid
  (module
    (type $sig (func (param i32 i32) (result i32)))
    (type $F (fiber $sig))
    (func $bad (param (ref $F)) (param i32) (result i32) (i32.const 0))
    (func (result i32) (fiber.new $F $bad) (drop) (i32.const 0)))
  "fiber function must take at least fiber ref and resume arguments")

(assert_invalid
  (module
    (type $sig (func (param i32) (result i32)))
    (type $F (fiber $sig))
    (func $bad (param (ref $F)) (param i64) (result i32) (i32.const 0))
    (func (result i32) (fiber.new $F $bad) (drop) (i32.const 0)))
  "fiber function resume parameter types must match fiber resume parameter types")

;; The fiber reference sits below the resume arguments, not above them.
(assert_invalid
  (module
    (type $sig (func (param i32) (result i32)))
    (type $F (fiber $sig))
    (func $g (param (ref $F)) (param i32) (result i32) (i32.const 0))
    (func (result i32)
      (local $f (ref null $F))
      (local.set $f (fiber.new $F $g))
      (block $s (result i32)
        (i32.const 7)
        (local.get $f)
        (fiber.resume $F $s))))
  "type mismatch")

;; The branch target of `fiber.resume` must accept the suspend types.
(assert_invalid
  (module
    (type $sig (func (param i32) (result i32)))
    (type $F (fiber $sig))
    (func $g (param (ref $F)) (param i32) (result i32) (i32.const 0))
    (func (result i32)
      (local $f (ref null $F))
      (local.set $f (fiber.new $F $g))
      (block $s (result i64)
        (local.get $f)
        (i32.const 7)
        (fiber.resume $F $s)
        (drop) (i64.const 0))
      (drop) (i32.const 0)))
  "fiber suspend types do not match label types")

;; `fiber.suspend` takes the fiber reference on top.
(assert_invalid
  (module
    (type $sig (func (param i32) (result i32)))
    (type $F (fiber $sig))
    (func $bad (param $self (ref $F)) (param $arg i32) (result i32)
      (drop (fiber.suspend $F (local.get $self) (i32.const 1)))
      (i32.const 0)))
  "type mismatch")

(assert_invalid
  (module
    (type $sig (func))
    (type $F (fiber $sig))
    (func $bad (param $c (ref null $F))
      (fiber.resume $F 10 (local.get $c))))
  "unknown label")
