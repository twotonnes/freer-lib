#lang racket/base

;; Benchmark: rebellion typed records (define-record-type) and untyped records
;; (rebellion/collection/record) against plain Racket structs, for field read,
;; construction, keyword construction, field update, lens get/set, and the
;; one-time per-type setup cost.
;;
;; Method: each operation point is one expression evaluated n times in a plain
;; for loop, its result stored into a box so no operation can be dead code. n
;; is calibrated per point so one timed call takes at least ~1 ms. Each point
;; runs 3 warm-ups, then 15 timed repetitions, each preceded by a major
;; garbage collection. Reported: median, IQR, ns per operation, allocated bytes
;; per operation, GC milliseconds per timed call. A floor point (vector-ref +
;; set-box!) measures the loop itself; per-op marginal cost = ns/op minus the
;; floor. Fixed-block points measure per-type setup (make-record-implementation
;; vs make-struct-type), macro expansion, and top-level evaluation.

(require
 racket/list
 racket/set
 racket/vector
 rebellion/type/record
 rebellion/collection/record
 (only-in rebellion/collection/keyset/low-dependency keyset)
 (file "/home/nni/Projects/freer-lib/lens/lens.rkt")
 (file "/home/nni/Projects/freer-lib/benchmark/stats.rkt"))

;; =============================================================
;; Facilities
;; =============================================================

;; --- plain structs

(struct s1 (a) #:transparent)
(struct s2 (a b) #:transparent)
(struct s3 (a b c) #:transparent)

;; native keyword constructors: isolates plain keyword-argument cost
(define (k1 #:a a) (s1 a))
(define (k2 #:a a #:b b) (s2 a b))
(define (k3 #:a a #:b b #:c c) (s3 a b c))

;; --- rebellion typed records

(define-record-type tr1 (a))
(define-record-type tr2 (a b))
(define-record-type tr3 (a b c))
(define-record-setter tr2) ; gives tr2-set

;; --- rebellion untyped records (public, contracted API: record, record-ref,
;; --- record-merge2 are used exactly as a client of the library would)

;; --- local clone of the untyped record, mirroring rebellion's algorithm
;; --- (record.rkt + keyset/low-dependency.rkt) without module-boundary
;; --- contracts, to separate algorithm cost from contract cost.

(struct clone-keyset (sorted-vector index-hash))
(struct clone-rec (keywords values))

(define (clone-make-keyset sorted-vec)
  (define size (vector-length sorted-vec))
  (let loop ([i 0] [h (hasheq)])
    (if (< i size)
        (loop (add1 i) (hash-set h (vector-ref sorted-vec i) i))
        (clone-keyset sorted-vec h))))

(define (clone-list->keyset kws)
  (clone-make-keyset
   (vector->immutable-vector
    (list->vector (remove-duplicates (sort kws keyword<?))))))

(define clone-record
  (make-keyword-procedure
   (lambda (kws vs)
     (clone-rec (clone-list->keyset kws)
                (vector->immutable-vector (list->vector vs))))))

(define (clone-record-ref r kw)
  (define index
    (hash-ref (clone-keyset-index-hash (clone-rec-keywords r)) kw #f))
  (and index (vector-ref (clone-rec-values r) index)))

(define (clone-keyset->set keys)
  (for/set ([kw (in-vector (clone-keyset-sorted-vector keys))]) kw))

(define (clone-build-record builder keys)
  (clone-rec
   keys
   (vector->immutable-vector
    (for/vector #:length (vector-length (clone-keyset-sorted-vector keys))
      ([kw (in-vector (clone-keyset-sorted-vector keys))])
      (builder kw)))))

(define (clone-record-merge2 rec1 rec2)
  (define keys1 (clone-rec-keywords rec1))
  (define keys2 (clone-rec-keywords rec2))
  (define merged-keys
    (clone-list->keyset
     (set->list (set-union (clone-keyset->set keys1)
                           (clone-keyset->set keys2)))))
  (clone-build-record
   (lambda (kw)
     (define in1? (hash-ref (clone-keyset-index-hash keys1) kw #f))
     (define in2? (hash-ref (clone-keyset-index-hash keys2) kw #f))
     (cond
       [(and in1? in2?)
        (vector-ref (clone-rec-values rec2) in2?)]
       [in1? (vector-ref (clone-rec-values rec1) in1?)]
       [else (vector-ref (clone-rec-values rec2) in2?)]))
   merged-keys))

;; --- lenses over each facility, shaped exactly like struct/lens output

(define l-s2-b (lens s2-b (lambda (nv x) (struct-copy s2 x [b nv]))))
(define l-tr2-b (lens tr2-b (lambda (nv x) (tr2 #:a (tr2-a x) #:b nv))))
(define l-u2-b
  (lens (lambda (r) (record-ref r '#:b))
        (lambda (nv r) (record-merge2 r (record #:b nv)))))

;; ---------- mechanism anchors: bare chaperone, contract calls

(define pairp (cons 1 2))
(define chaperoned-car (chaperone-procedure car (lambda (v) v)))

(module m racket/base
  (require racket/contract/base)
  (provide (contract-out [f (-> any/c any/c)]))
  (define (f x) x))
(require (prefix-in m: 'm))

(module m2 racket/base
  (require racket/contract/base rebellion/collection/record)
  (provide (contract-out [f2 (-> record? any/c)]))
  (define (f2 x) 1))
(require (prefix-in m2: 'm2))

;; --- fixed operands

(define a0 1)
(define b0 2)
(define c0 3)
(define b9 9)
(define c9 9)

(define x1 (s1 1))
(define x2 (s2 1 2))
(define x3 (s3 1 2 3))
(define tx1 (tr1 #:a 1))
(define tx2 (tr2 #:a 1 #:b 2))
(define tx3 (tr3 #:a 1 #:b 2 #:c 3))
(define ux1 (record #:a 1))
(define ux2 (record #:a 1 #:b 2))
(define ux3 (record #:a 1 #:b 2 #:c 3))
(define cx2 (clone-record #:a 1 #:b 2))

;; =============================================================
;; Correctness prelude: never measure an expression that is wrong
;; =============================================================

(define (check! label v expected)
  (unless (equal? v expected)
    (error 'bench "wrong result for ~a: got ~v" label v)))

(check! "read/struct" (s2-b x2) 2)
(check! "read/typed" (tr2-b tx2) 2)
(check! "read/untyped" (record-ref ux2 '#:b) 2)
(check! "read/clone" (clone-record-ref cx2 '#:b) 2)
(check! "read/lens-struct" (view-l l-s2-b x2) 2)
(check! "read/lens-typed" (view-l l-tr2-b tx2) 2)
(check! "read/lens-untyped" (view-l l-u2-b ux2) 2)
(check! "set/struct" (s2-b (set-l l-s2-b 9 x2)) 9)
(check! "set/typed" (tr2-b (set-l l-tr2-b 9 tx2)) 9)
(check! "set/untyped" (record-ref (set-l l-u2-b 9 ux2) '#:b) 9)
(check! "set/struct-copy" (s2-b (struct-copy s2 x2 [b 9])) 9)
(check! "set/typed-setter" (tr2-b (tr2-set tx2 #:b 9)) 9)
(check! "set/typed-rebuild" (tr2-b (tr2 #:a (tr2-a tx2) #:b 9)) 9)
(check! "set/typed-rebuild-3" (tr3-c (tr3 #:a (tr3-a tx3) #:b (tr3-b tx3) #:c 9)) 9)
(check! "set/untyped-merge2" (record-ref (record-merge2 ux2 (record #:b 9)) '#:b) 9)
(check! "set/untyped-merge2-3" (record-ref (record-merge2 ux3 (record #:c 9)) '#:c) 9)
(check! "set/untyped-rebuild" (record-ref (record #:a (record-ref ux2 '#:a) #:b 9) '#:b) 9)
(check! "set/clone-merge2" (clone-record-ref (clone-record-merge2 cx2 (clone-record #:b 9)) '#:b) 9)
(check! "make/clone" (clone-record-ref (clone-record #:a 1 #:b 2) '#:b) 2)
(check! "make/typed-eq" (equal? (tr2 #:a 1 #:b 2) tx2) #t)
(check! "make/untyped-eq" (equal? (record #:a 1 #:b 2) ux2) #t)

;; =============================================================
;; Harness
;; =============================================================

(struct point (name run) #:transparent)

(define sink (box #f))
(define v0 (vector 7))

(define-syntax-rule (define-point name e)
  (define name
    (point (quote name)
           (lambda (n) (for ([i (in-range n)]) (set-box! sink e))))))

(define reps 15)
(define warmups 3)
(define calibrate-target-ms 1.0)
(define calibrate-cap 4194304)

;; Type: (-> (-> Natural Void) Natural)
(define (calibrate! run)
  (let loop ([n 1024])
    (define t0 (current-inexact-monotonic-milliseconds))
    (run n)
    (define t1 (current-inexact-monotonic-milliseconds))
    (if (or (>= (- t1 t0) calibrate-target-ms) (>= n calibrate-cap))
        n
        (loop (* 2 n)))))

(define all-rows '())

(define (record-row! row)
  (set! all-rows (cons row all-rows)))

(define (measure-point! p)
  (define n (calibrate! (point-run p)))
  (for ([i (in-range warmups)]) ((point-run p) n))
  (define rows
    (for/list ([r (in-range reps)])
      (collect-garbage)
      (define b0 (current-memory-use 'cumulative))
      (define g0 (current-gc-milliseconds))
      (define t0 (current-inexact-monotonic-milliseconds))
      ((point-run p) n)
      (define t1 (current-inexact-monotonic-milliseconds))
      (define g1 (current-gc-milliseconds))
      (define b1 (current-memory-use 'cumulative))
      (list (- t1 t0) (- b1 b0) (- g1 g0))))
  (define times (map car rows))
  (define byts (map cadr rows))
  (define gcs (map caddr rows))
  (define st (summarise times))
  (define med (summary-median st))
  (define ns-op (* 1e6 (/ med n)))
  (define b-op (/ (summary-median (summarise byts)) n))
  (define gc-med (summary-median (summarise gcs)))
  (define iqr (summary-iqr st))
  (define flag (if (> iqr (* 0.2 med)) "SPREAD" ""))
  (record-row! (list (point-name p) n
                     (exact->inexact med) (exact->inexact iqr)
                     (exact->inexact ns-op) (exact->inexact b-op)
                     (exact->inexact gc-med)))
  (fprintf (current-error-port) "done ~a~n" (point-name p))
  (printf "| ~a | ~a | ~a | ~a | ~a | ~a | ~a | ~a |~n"
          (point-name p) n
          (~2 (exact->inexact med))
          (~2 (exact->inexact iqr))
          (~2 (exact->inexact ns-op))
          (~2 (exact->inexact b-op))
          (~2 (exact->inexact gc-med))
          flag))

;; fixed-signature number formatting
(define (~2 x) (if (integer? x) x (string->number (real->decimal-string x 2))))

;; =============================================================
;; Points
;; =============================================================

;; --- floor: the loop itself plus set-box! and one vector fetch

(define-point p-floor (vector-ref v0 0))

;; --- field read

(define-point p-r-s1 (s1-a x1))
(define-point p-r-s2 (s2-b x2))
(define-point p-r-s3 (s3-c x3))
(define-point p-r-tr1 (tr1-a tx1))
(define-point p-r-tr2 (tr2-b tx2))
(define-point p-r-tr3 (tr3-c tx3))
(define-point p-r-u1 (record-ref ux1 '#:a))
(define-point p-r-u2 (record-ref ux2 '#:b))
(define-point p-r-u3 (record-ref ux3 '#:c))
(define-point p-r-cl2 (clone-record-ref cx2 '#:b))
(define-point p-r-l-s2 (view-l l-s2-b x2))
(define-point p-r-l-tr2 (view-l l-tr2-b tx2))
(define-point p-r-l-u2 (view-l l-u2-b ux2))

;; --- construction

(define-point p-m-s1 (s1 a0))
(define-point p-m-s2 (s2 a0 b0))
(define-point p-m-s3 (s3 a0 b0 c0))
(define-point p-m-k2 (k2 #:a a0 #:b b0))
(define-point p-m-k2u (k2 #:b b0 #:a a0))
(define-point p-m-k3 (k3 #:a a0 #:b b0 #:c c0))
(define-point p-m-tr1 (tr1 #:a a0))
(define-point p-m-tr2 (tr2 #:a a0 #:b b0))
(define-point p-m-tr2u (tr2 #:b b0 #:a a0))
(define-point p-m-tr3 (tr3 #:a a0 #:b b0 #:c c0))
(define-point p-m-u1 (record #:a a0))
(define-point p-m-u2 (record #:a a0 #:b b0))
(define-point p-m-u2u (record #:b b0 #:a a0))
(define-point p-m-u3 (record #:a a0 #:b b0 #:c c0))
(define-point p-m-cl2 (clone-record #:a a0 #:b b0))

;; --- field update / rebuild

(define-point p-s-s2 (struct-copy s2 x2 [b b9]))
(define-point p-s-s3 (struct-copy s3 x3 [c c9]))
(define-point p-s-tr2 (tr2 #:a (tr2-a tx2) #:b b9))
(define-point p-s-tr3 (tr3 #:a (tr3-a tx3) #:b (tr3-b tx3) #:c c9))
(define-point p-s-trs2 (tr2-set tx2 #:b b9))
(define-point p-s-u2 (record-merge2 ux2 (record #:b b9)))
(define-point p-s-u2r (record #:a (record-ref ux2 '#:a) #:b b9))
(define-point p-s-u3 (record-merge2 ux3 (record #:c c9)))
(define-point p-s-cl2 (clone-record-merge2 cx2 (clone-record #:b b9)))
;; --- predicates

(define-point p-p-s2 (s2? x2))
(define-point p-p-tr1 (tr1? tx1))
(define-point p-p-tr2 (tr2? tx2))
(define-point p-p-tr3 (tr3? tx3))
(define-point p-p-u2 (record? ux2))

;; --- lens set

(define-point p-s-l-s2 (set-l l-s2-b b9 x2))
(define-point p-s-l-tr2 (set-l l-tr2-b b9 tx2))
(define-point p-s-l-u2 (set-l l-u2-b b9 ux2))

;; --- mechanism anchors

(define-point p-x-chaperone (chaperoned-car pairp))
(define-point p-x-contract (m:f 1))
(define-point p-x-contract-chaperoned-pred (m2:f2 ux2))

(define all-points
  (list p-floor
        p-r-s1 p-r-s2 p-r-s3
        p-r-tr1 p-r-tr2 p-r-tr3
        p-r-u1 p-r-u2 p-r-u3
        p-r-cl2
        p-r-l-s2 p-r-l-tr2 p-r-l-u2
        p-p-s2 p-p-tr1 p-p-tr2 p-p-tr3 p-p-u2
        p-m-s1 p-m-s2 p-m-s3
        p-m-k2 p-m-k2u p-m-k3
        p-m-tr1 p-m-tr2 p-m-tr2u p-m-tr3
        p-m-u1 p-m-u2 p-m-u2u p-m-u3
        p-m-cl2
        p-s-s2 p-s-s3
        p-s-tr2 p-s-tr3 p-s-trs2
        p-s-u2 p-s-u2r p-s-u3
        p-s-cl2
        p-s-l-s2 p-s-l-tr2 p-s-l-u2
        p-x-chaperone p-x-contract p-x-contract-chaperoned-pred))

;; =============================================================
;; Fixed-block measurements: per-type setup, expansion, evaluation
;; =============================================================

(define types-per-rep 20)

(define (setup-typed!)
  (for ([i (in-range types-per-rep)])
    (make-record-implementation (record-type 'bench-typed (keyset #:a #:b)))))

(define (setup-plain!)
  (for ([i (in-range types-per-rep)])
    (make-struct-type 'bench-plain #f 2 0)))

(define expand-ns (make-base-namespace))
(parameterize ([current-namespace expand-ns])
  (namespace-require 'rebellion/type/record))
(define rec-form (cons 'begin (make-list types-per-rep '(define-record-type bench-x (a b)))))
(define stx-form (cons 'begin (make-list types-per-rep '(struct bench-x (a b)))))

(define (expand-records!)
  (parameterize ([current-namespace expand-ns]) (expand rec-form)))

(define (expand-structs!)
  (parameterize ([current-namespace expand-ns]) (expand stx-form)))

(define (eval-fresh! form)
  (define ns (make-base-namespace))
  (parameterize ([current-namespace ns])
    (namespace-require 'rebellion/type/record)
    (eval form)))

(define (measure-fixed! name thunk)
  (for ([i (in-range warmups)]) (thunk))
  (define times
    (for/list ([r (in-range reps)])
      (collect-garbage)
      (define t0 (current-inexact-monotonic-milliseconds))
      (thunk)
      (define t1 (current-inexact-monotonic-milliseconds))
      (- t1 t0)))
  (define st (summarise times))
  (define med (summary-median st))
  (define per-type-us (* 1000 (/ med types-per-rep)))
  (define flag (if (> (summary-iqr st) (* 0.2 med)) "SPREAD" ""))
  (record-row! (list name 'fixed
                     (exact->inexact med) (exact->inexact (summary-iqr st))
                     (exact->inexact per-type-us) 0 0))
  (printf "| ~a | fixed | ~a | ~a | ~a us/type | | | ~a |~n"
          name
          (~2 (exact->inexact med))
          (~2 (exact->inexact (summary-iqr st)))
          (~2 (exact->inexact per-type-us))
          flag))

;; =============================================================
;; Run
;; =============================================================

(printf "racket ~a, vm ~a, ~a reps, ~a warmups~n~n"
        (version) (system-type 'vm) reps warmups)
(printf "| point | n | median ms | iqr ms | ns/op | B/op | gc ms | flag |~n")
(printf "|---+---+---+---+---+---+---+---|~n")
(for ([p (in-list all-points)]) (measure-point! p))

(printf "~n| fixed point | | median ms | iqr ms | per-type | | | flag |~n")
(printf "|---+---+---+---+---+---+---+---|~n")
(measure-fixed! 'setup/make-record-implementation setup-typed!)
(measure-fixed! 'setup/make-struct-type setup-plain!)
(measure-fixed! 'compile/expand-record expand-records!)
(measure-fixed! 'compile/expand-struct expand-structs!)
(measure-fixed! 'compile/eval-record (lambda () (eval-fresh! rec-form)))
(measure-fixed! 'compile/eval-struct (lambda () (eval-fresh! stx-form)))
(measure-fixed! 'compile/eval-empty (lambda () (eval-fresh! '(void))))

;; raw dump, beside this script (where the committed results file lives), so the
;; path does not depend on which scratch directory the run happens to start in
(define script-dir
  (let-values ([(dir name must-be-dir?)
                (split-path (variable-reference->module-source (#%variable-reference)))])
    dir))
(define results-file (build-path script-dir "record-bench-results.rktd"))

;; the dump is data, not an assertion: a failed write must not fail the run
(with-handlers ([exn:fail:filesystem?
                 (lambda (e) (eprintf "results dump skipped: ~a~n" (exn-message e)))])
  (call-with-output-file results-file
    (lambda (out)
      (write (list (cons 'racket-version (version))
                   (cons 'vm (system-type 'vm))
                   (cons 'reps reps)
                   (cons 'warmups warmups)
                   (cons 'points (reverse all-rows)))
             out))
    #:exists 'replace))

(displayln "bench complete")
