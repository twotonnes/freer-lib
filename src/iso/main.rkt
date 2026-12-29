#lang racket/base

(provide (all-defined-out))

(require
 "../lens/main.rkt")

(struct iso (to-proc from-proc) #:transparent)

;; Type: (-> Iso Any Any)
(define (iso-to i d)
  ((iso-to-proc i) d))

;; Type: (-> Iso Any Any)
(define (iso-from i d)
  ((iso-from-proc i) d))

;; Type: (-> Iso Lens)
(define (iso->lens i)
  (lens
   (iso-to-proc i)
   (lambda (new-value structure)
     ((iso-from-proc i) new-value))))

;; Type: (-> Lens Iso Lens)
(define (compose-lens-iso inner outer)
  (lens
   (lambda (s) (view-l inner (iso-to outer s)))
   (lambda (v s) (iso-from outer (set-l inner v (iso-to outer s))))))

;; Type: (-> Iso Lens Lens)
(define (compose-iso-lens inner outer)
  (lens
   (lambda (s) (iso-to inner (view-l outer s)))
   (lambda (v s) (set-l outer (iso-from inner v) s))))

;; Type: (-> Iso Iso Iso)
(define (compose-iso inner outer)
  (iso
   (lambda (s) (iso-to inner (iso-to outer s)))
   (lambda (s) (iso-from outer (iso-from inner s)))))


(module+ test
  (require
   rackunit
   racket/list
   "../lens/main.rkt")

  (define double (iso (lambda (x) (* 2 x)) (lambda (y) (/ y 2))))

  (test-case "iso-to: should apply the to-procedure"
    (check-equal? (iso-to double 3) 6))

  (test-case "iso-from: should apply the from-procedure"
    (check-equal? (iso-from double 6) 3))

  (test-case "iso: should return the original value after a round trip"
    (check-equal? (iso-from double (iso-to double 5)) 5))

  (test-case "iso->lens: should view the to-value of the structure"
    (check-equal? (view-l (iso->lens double) 3) 6))

  (test-case "iso->lens: should set the from-value of the new value and ignore the old structure"
    (check-equal? (set-l (iso->lens double) 8 'ignored-structure) 4))

  ;; Fixtures for the traversal feature's iso cases (test plan, cases 25-28).
  (define left (lens first (lambda (nv s) (list-set s 0 nv))))
  (define vector-list (iso vector->list list->vector))

  ;; Case 25 (AC-10).
  (test-case "compose-lens-iso: should view and set through both parts and obey the lens laws"
    (define li (compose-lens-iso left vector-list))
    (check-equal? (view-l li '#(1 2)) 1)
    (check-equal? (set-l li 9 '#(1 2)) '#(9 2))
    (check-equal? (view-l li (set-l li 9 '#(1 2))) 9)
    (check-equal? (set-l li (view-l li '#(1 2)) '#(1 2)) '#(1 2)))

  ;; Case 26 (AC-10).
  (test-case "compose-iso-lens: should view and set through both parts and obey the lens laws"
    (define il (compose-iso-lens double left))
    (check-equal? (view-l il '(3 4)) 6)
    (check-equal? (set-l il 10 '(3 4)) '(5 4))
    (check-equal? (view-l il (set-l il 10 '(3 4))) 10)
    (check-equal? (set-l il (view-l il '(3 4)) '(3 4)) '(3 4)))

  ;; Case 27 (AC-10).
  (test-case "compose-iso: should convert through both isos and obey the iso laws"
    (define ii (compose-iso double (iso add1 sub1)))
    (check-equal? (iso-to ii 3) 8)
    (check-equal? (iso-from ii (iso-to ii 3)) 3))

  ;; Case 28 (AC-11).
  (test-case "iso: should compare field-wise when two isos are built from the same functions, and keep its operations unchanged"
    (define i1 (iso add1 sub1))
    (define i2 (iso add1 sub1))
    (check-true (equal? i1 i2))
    (check-equal? (iso-to i1 3) 4)
    (check-equal? (iso-from i1 4) 3)))
