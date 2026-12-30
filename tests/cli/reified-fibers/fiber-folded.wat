;; RUN: print --fold-instructions %

;; Folded printing drives `ModuleArity`, so this pins the stack arity of all
;; four fiber instructions: `fiber.new` consumes only its prefix arguments,
;; `fiber.resume`/`fiber.resume_throw` consume the fiber reference plus their
;; arguments, and `fiber.suspend` consumes the suspend values plus the fiber.
(module
  (type $sig (func (param i32) (result i32)))
  (type $F (fiber $sig))
  (tag $e (param i32))

  (func $gen (param $self (ref $F)) (param $start i32) (param $arg i32) (result i32)
    (drop (fiber.suspend $F (local.get $start) (local.get $self)))
    (i32.const -1)
  )

  (func (export "resume") (result i32)
    (local $f (ref null $F))
    (local.set $f (fiber.new $F $gen (i32.const 0)))
    (block $s (result i32)
      (local.get $f)
      (i32.const 7)
      (fiber.resume $F $s))
  )

  (func (export "throw") (result i32)
    (local $f (ref null $F))
    (local.set $f (fiber.new $F $gen (i32.const 0)))
    (block $s (result i32)
      (local.get $f)
      (i32.const 99)
      (fiber.resume_throw $F $e $s))
  )
)
