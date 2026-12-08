#lang racket/base
;; Diag 19: add back the pieces of rebellion's struct-prop-maker one at a
;; time until the final accessor turns slow (chaperoned).
(require racket/list rebellion/type/tuple rebellion/type/tuple/base
         rebellion/type/struct)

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

(define (build variant)
  (define type (tuple-type (string->symbol (format "t~a" variant)) (list 'p 'q)))
  (define (get-predicate d)
    (procedure-rename (struct-descriptor-predicate d) (tuple-type-predicate-name type)))
  (define (get-constructor d)
    (procedure-rename (struct-descriptor-constructor d) (tuple-type-constructor-name type)))
  (define (get-accessor d)
    (procedure-rename (struct-descriptor-accessor d) (tuple-type-accessor-name type)))
  (define descriptor
    (make-struct-implementation
     #:name (tuple-type-name type)
     #:immutable-fields (tuple-type-size type)
     #:constructor-name (tuple-type-constructor-name type)
     #:guard #f
     #:inspector (current-inspector)
     #:property-maker
     (λ (d)
       (case variant
         [(0) '()]
         [(1) (get-accessor d) '()]
         [(2) (get-predicate d) (get-constructor d) (get-accessor d) '()]
         [(3) (get-predicate d) '()]
         [(4) (get-constructor d) '()]))))
  (define acc (get-accessor descriptor))
  (define inst ((struct-descriptor-constructor descriptor) 1 2))
  (cons acc inst))

(for ([variant (in-list '(0 1 2 3 4))])
  (define pair (build variant)) (define acc (car pair)) (define inst (cdr pair))
  (for ([i (in-range 200000)]) (set-box! sink (acc inst 1)))
  (time-it! (format "variant ~a" variant) (lambda () (acc inst 1))))

;; and rebellion's, same shape
(define td (make-tuple-implementation (tuple-type 'theirs (list 'p 'q))
                                      #:property-maker (λ (d) '())))
(define tacc (tuple-descriptor-accessor td))
(define tinst ((tuple-descriptor-constructor td) 1 2))
(for ([i (in-range 200000)]) (set-box! sink (tacc tinst 1)))
(time-it! "rebellion" (lambda () (tacc tinst 1)))
