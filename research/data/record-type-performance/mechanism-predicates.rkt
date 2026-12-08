#lang racket/base
;; Diag 20: the predicate path. Handlers call (effect? desc) on every effect.
(require racket/list rebellion/type/record rebellion/type/record/base
         rebellion/type/record/descriptor rebellion/collection/record
         (only-in rebellion/collection/keyset/low-dependency keyset))

(struct s2 (a b) #:transparent)
(define x2 (s2 1 2))
(define-record-type tr2 (a b))
(define tx2 (tr2 #:a 1 #:b 2))
(define rd (make-record-implementation (record-type 'mrec (keyset #:a #:b))))
(define rpred (record-descriptor-predicate rd))

(printf "tr2? chaperone? ~a~n" (chaperone? tr2?))
(printf "record-descriptor-predicate result chaperone? ~a~n" (chaperone? rpred))
(printf "record? chaperone? ~a~n" (chaperone? record?))

(define n 1000000)
(define sink (box #f))
(define (time-it! label thunk)
  (collect-garbage)
  (define b0 (current-memory-use 'cumulative))
  (define t0 (current-inexact-monotonic-milliseconds))
  (for ([i (in-range n)]) (set-box! sink (thunk)))
  (define t1 (current-inexact-monotonic-milliseconds))
  (define b1 (current-memory-use 'cumulative))
  (printf "~a: ~a ns/op, ~a B/op~n" label
          (real->decimal-string (* 1e6 (/ (- t1 t0) n)) 2)
          (real->decimal-string (/ (- b1 b0) n) 2)))

(for ([i (in-range 200000)])
  (set-box! sink (s2? x2))
  (set-box! sink (tr2? tx2)))
(time-it! "struct predicate (s2?)" (lambda () (s2? x2)))
(time-it! "typed record predicate (tr2?)" (lambda () (tr2? tx2)))
