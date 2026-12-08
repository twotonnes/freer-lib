#lang racket/base

;; Diagnostic 2: isolate the cost of (a) the generic make-struct-type accessor
;; on a precreated instance, (b) procedure-rename / chaperone dispatch,
;; (c) a first-order contract call, against (d) a direct struct accessor.

(require racket/list rebellion/type/record rebellion/collection/record)

(struct s2 (a b) #:transparent)
(define x2 (s2 1 2))
(define-record-type tr2 (a b))
(define tx2 (tr2 #:a 1 #:b 2))
(define ux2 (record #:a 1 #:b 2))

(define-values (st sc sp sa sm) (make-struct-type 'foo #f 2 0))
(define foo (sc 1 2))
(define renamed-generic (procedure-rename sa 'renamed-accessor))

(define renamed-closure (procedure-rename (lambda (p) (car p)) 'renamed-closure))
(define plain-closure (lambda (p) (car p)))
(define pairp (cons 1 2))

;; a chaperone to compare dispatch cost (wrapper takes the args)
(define chaperoned (chaperone-procedure car (lambda (v) v)))

;; a first-order contract, as an untyped client of a contract-out'd function
(module m racket/base
  (require racket/contract/base)
  (provide (contract-out [f (-> any/c any/c)] [g (-> pair? any/c)]))
  (define (f x) x)
  (define (g p) (car p)))
(require (prefix-in m: 'm))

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

;; warm up everything
(for ([i (in-range 200000)])
  (set-box! sink (s2-b x2))
  (set-box! sink (tr2-b tx2))
  (set-box! sink (record-ref ux2 '#:b))
  (set-box! sink (sa foo 1))
  (set-box! sink (renamed-generic foo 1))
  (set-box! sink (chaperoned pairp))
  (set-box! sink (m:f 1))
  (set-box! sink (m:g pairp)))

(time-it! "direct struct accessor (s2-b)" (lambda () (s2-b x2)))
(time-it! "plain closure" (lambda () (plain-closure pairp)))
(time-it! "renamed closure" (lambda () (renamed-closure pairp)))
(time-it! "chaperoned car" (lambda () (chaperoned pairp)))
(time-it! "generic accessor, precreated (foo)" (lambda () (sa foo 1)))
(time-it! "renamed generic accessor" (lambda () (renamed-generic foo 1)))
(time-it! "contract f (-> any/c any/c)" (lambda () (m:f 1)))
(time-it! "contract g (-> pair? any/c)" (lambda () (m:g pairp)))
(time-it! "typed record accessor (tr2-b)" (lambda () (tr2-b tx2)))
(time-it! "record-ref contracted" (lambda () (record-ref ux2 '#:b)))

(printf "renamed-closure chaperone? ~a impersonator? ~a~n"
        (chaperone? renamed-closure) (impersonator? renamed-closure))
(printf "renamed-generic chaperone? ~a~n" (chaperone? renamed-generic))
(printf "tr2-b chaperone? ~a~n" (chaperone? tr2-b))
(printf "record-ref chaperone? ~a~n" (chaperone? record-ref))
(printf "record? chaperone? ~a~n" (chaperone? record?))
