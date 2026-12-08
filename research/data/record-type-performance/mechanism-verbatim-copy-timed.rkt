#lang racket/base
;; Diag 18 (clean): TIME my verbatim-copy tuple accessor vs rebellion's.
;; procedure-rename disguises chaperones, so bytes/op is the ground truth.
(require racket/list rebellion/type/tuple rebellion/type/tuple/base
         rebellion/type/struct)

(define type (tuple-type 'mt2 (list 'p 'q)))

(define (get-accessor descriptor)
  (procedure-rename (struct-descriptor-accessor descriptor)
                    (tuple-type-accessor-name type)))

(define descriptor
  (make-struct-implementation
   #:name (tuple-type-name type)
   #:immutable-fields (tuple-type-size type)
   #:constructor-name (tuple-type-constructor-name type)
   #:guard #f
   #:inspector (current-inspector)
   #:property-maker (λ (d) (get-accessor d) '())))

(define my-acc (get-accessor descriptor))
(define my-inst ((struct-descriptor-constructor descriptor) 1 2))

(define td (make-tuple-implementation (tuple-type 'theirs (list 'p 'q))
                                      #:property-maker (λ (d) '())))
(define their-acc (tuple-descriptor-accessor td))
(define their-inst ((tuple-descriptor-constructor td) 1 2))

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
  (set-box! sink (my-acc my-inst 1))
  (set-box! sink (their-acc their-inst 1)))
(time-it! "my copy accessor" (lambda () (my-acc my-inst 1)))
(time-it! "rebellion tuple accessor" (lambda () (their-acc their-inst 1)))
