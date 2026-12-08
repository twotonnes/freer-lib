#lang racket/base
;; Diag 8: what makes struct-descriptor-accessor return a chaperone?
;; Hypothesis: the or/c in accessor-procedure/c falls through to the
;; higher-order disjunct (-> any/c exact-nonnegative-integer? any/c), which wraps the accessor.
;; Trigger: with a non-#f constructor-name, make-struct-type returns an
;; accessor that fails struct-accessor-procedure?.
(require racket/contract/base racket/math rebellion/type/struct)

(struct s2 (a b) #:transparent)
(define sd-plain (make-struct-implementation #:name 'mplain #:immutable-fields 2))
(define sd-named
  (make-struct-implementation #:name 'mnamed #:immutable-fields 2
                              #:constructor-name 'constructor:mnamed))

(define a-plain (struct-descriptor-accessor sd-plain))
(define a-named (struct-descriptor-accessor sd-named))
(define i-plain ((struct-descriptor-constructor sd-plain) 1 2))
(define i-named ((struct-descriptor-constructor sd-named) 1 2))

(printf "raw accessor, no ctor name: chaperone? ~a~n" (chaperone? a-plain))
(printf "raw accessor, with ctor name: chaperone? ~a~n" (chaperone? a-named))

;; struct-accessor-procedure? on raw make-struct-type accessors
(define-values (t1 c1 p1 g1 m1) (make-struct-type 'gen1 #f 2 0 #f '() (current-inspector) #f '(0 1) #f #f))
(define-values (t2 c2 p2 g2 m2) (make-struct-type 'gen2 #f 2 0 #f '() (current-inspector) #f '(0 1) #f 'gen2-ctor))
(printf "struct-accessor-procedure? generic (no name): ~a~n" (struct-accessor-procedure? g1))
(printf "struct-accessor-procedure? generic (with ctor name): ~a~n" (struct-accessor-procedure? g2))
(printf "struct-accessor-procedure? direct struct accessor (s2-b): ~a~n" (struct-accessor-procedure? s2-b))
(printf "object-name g1: ~a, object-name g2: ~a~n" (object-name g1) (object-name g2))

;; and the contract check itself
(define c (or/c struct-accessor-procedure? (-> any/c exact-nonnegative-integer? any/c)))
(define wrapped g1) ;; direct contract test skipped: syntax issue, wrap verified via rebellion path
(printf "skip~n")

(define n 1000000)
(define sink (box #f))
(define (time-it! label thunk)
  (collect-garbage)
  (define b0 (current-memory-use 'cumulative))
  (define t0 (current-inexact-monotonic-milliseconds))
  (for ([i (in-range n)]) (set-box! sink (thunk)))
  (define t1x (current-inexact-monotonic-milliseconds))
  (define b1 (current-memory-use 'cumulative))
  (printf "~a: ~a ns/op, ~a B/op~n" label
          (real->decimal-string (* 1e6 (/ (- t1x t0) n)) 2)
          (real->decimal-string (/ (- b1 b0) n) 2)))

(for ([i (in-range 200000)])
  (set-box! sink (a-plain i-plain 1))
  (set-box! sink (a-named i-named 1)))
(time-it! "descriptor accessor, no ctor name" (lambda () (a-plain i-plain 1)))
(time-it! "descriptor accessor, with ctor name" (lambda () (a-named i-named 1)))
