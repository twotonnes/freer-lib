#lang racket/base

(provide (all-defined-out))

(require
 (for-syntax racket/base
             racket/syntax)
 racket/list
 racket/vector
 "lens.rkt")

;; Type: (-> Any Lens)
(define (hash-lens key)
  (lens
   (lambda (h) (hash-ref h key))
   (lambda (new-v h) (hash-set h key new-v))))

;; Type: (-> Natural Lens)
(define (list-lens pos)
  (lens
   (lambda (lst) (list-ref lst pos))
   (lambda (new-v lst) (list-set lst pos new-v))))

;; Type: (-> Natural Lens)
(define (vector-lens pos)
  (lens
   (lambda (v) (vector-ref v pos))
   (lambda (new-v v)
     (define copy (vector-copy v))
     (vector-set! copy pos new-v)
     copy)))

(define-syntax (struct-lens stx)
  (syntax-case stx ()
    [(_ id field-id)
     (with-syntax ([accessor (format-id #'field-id "~a-~a" #'id #'field-id)])
       #'(lens
          accessor
          (lambda (new-v s) (struct-copy id s [field-id new-v]))))]))


(module+ test
  (require rackunit)

  (struct person (name age) #:transparent)

  (test-case "hash-lens: should view the value stored under the key"
    (check-equal? (view-l (hash-lens 'a) (hash 'a 1 'b 2)) 1))

  (test-case "hash-lens: should set the value without changing the original hash"
    ;; Given
    (define original (hash 'a 1 'b 2))

    ;; When
    (define updated (set-l (hash-lens 'a) 10 original))

    ;; Then
    (check-equal? (hash-ref updated 'a) 10)
    (check-equal? (hash-ref updated 'b) 2)
    (check-equal? (hash-ref original 'a) 1))

  (test-case "hash-lens: should raise an error when the key is missing"
    (check-exn exn:fail? (lambda () (view-l (hash-lens 'missing) (hash 'a 1)))))

  (test-case "struct-lens: should view a field of a struct"
    (check-equal? (view-l (struct-lens person name) (person "Ann" 30)) "Ann"))

  (test-case "struct-lens: should set a field without changing the original struct"
    ;; Given
    (define original (person "Ann" 30))

    ;; When
    (define updated (set-l (struct-lens person name) "Bob" original))

    ;; Then
    (check-equal? updated (person "Bob" 30))
    (check-equal? original (person "Ann" 30)))

  (test-case "list-lens: should view the item at the position when viewing a list"
    (define lst (list 1 2 3))
    (check-equal? (view-l (list-lens 0) lst) 1)
    (check-equal? (view-l (list-lens 1) lst) 2))

  (test-case "list-lens: should set the item and return a new list, leaving the original unchanged"
    ;; Given
    (define lst (list 1 2 3))

    ;; When
    (define updated (set-l (list-lens 1) 9 lst))

    ;; Then
    (check-equal? updated (list 1 9 3))
    (check-equal? lst (list 1 2 3)))

  (test-case "list-lens: should modify the item at the position through over-l"
    (check-equal? (over-l (list-lens 0) add1 (list 1 2 3)) (list 2 2 3)))

  (test-case "vector-lens: should view the item at the position when viewing a vector"
    (define v (vector 1 2 3))
    (check-equal? (view-l (vector-lens 0) v) 1)
    (check-equal? (view-l (vector-lens 1) v) 2))

  (test-case "vector-lens: should set the item and return a new vector, leaving the original unchanged"
    ;; Given
    (define v (vector 1 2 3))

    ;; When
    (define updated (set-l (vector-lens 1) 9 v))

    ;; Then
    (check-equal? updated (vector 1 9 3))
    (check-equal? v (vector 1 2 3)))

  (test-case "vector-lens: should modify the item through over-l, leaving the original unchanged"
    (define v (vector 1 2 3))
    (check-equal? (over-l (vector-lens 0) add1 v) (vector 2 2 3))
    (check-equal? v (vector 1 2 3)))

  (test-case "list-lens: should compose through compose-lens and lens-compose"
    ;; Given
    (define nested (list (list 1 2) (list 3 4)))

    ;; When / Then
    (check-equal? (view-l (compose-lens (list-lens 0) (list-lens 1)) nested) 3)
    (check-equal? (view-l (lens-compose (list-lens 1) (list-lens 0)) nested) 3)
    (check-equal? (set-l (compose-lens (list-lens 0) (list-lens 1)) 9 nested)
                  (list (list 1 2) (list 9 4)))
    (check-equal? nested (list (list 1 2) (list 3 4))))

  (test-case "vector-lens: should compose through compose-lens and lens-compose"
    ;; Given
    (define nested (list (vector 1 2) (vector 3 4)))

    ;; When / Then
    (check-equal? (view-l (compose-lens (vector-lens 1) (list-lens 0)) nested) 2)
    (check-equal? (view-l (lens-compose (list-lens 1) (vector-lens 0)) nested) 3)
    (check-equal? (set-l (compose-lens (vector-lens 1) (list-lens 0)) 9 nested)
                  (list (vector 1 9) (vector 3 4)))
    (check-equal? nested (list (vector 1 2) (vector 3 4))))

  (test-case "list-lens and vector-lens: should return the set value when viewed after setting (get-set law)"
    (define lst (list 1 2 3))
    (define v (vector 1 2 3))
    (check-equal? (view-l (list-lens 1) (set-l (list-lens 1) 9 lst)) 9)
    (check-equal? (view-l (vector-lens 1) (set-l (vector-lens 1) 9 v)) 9))

  (test-case "list-lens and vector-lens: should return the original structure when the viewed value is set back (set-get law)"
    (define lst (list 1 2 3))
    (define v (vector 1 2 3))
    (check-equal? (set-l (list-lens 1) (view-l (list-lens 1) lst) lst) lst)
    (check-equal? (set-l (vector-lens 1) (view-l (vector-lens 1) v) v) v))

  (test-case "list-lens and vector-lens: should keep only the later value when set twice (set-set law)"
    (define lst (list 1 2 3))
    (define v (vector 1 2 3))
    (check-equal? (set-l (list-lens 1) 2 (set-l (list-lens 1) 1 lst))
                  (set-l (list-lens 1) 2 lst))
    (check-equal? (set-l (vector-lens 1) 2 (set-l (vector-lens 1) 1 v))
                  (set-l (vector-lens 1) 2 v)))

  (test-case "list-lens: should raise an error when the position is outside the list"
    (define lst (list 1 2 3))
    (check-exn exn:fail? (lambda () (view-l (list-lens 5) lst)))
    (check-exn exn:fail? (lambda () (set-l (list-lens 5) 9 lst))))

  (test-case "vector-lens: should raise an error when the position is outside the vector"
    (define v (vector 1 2 3))
    (check-exn exn:fail? (lambda () (view-l (vector-lens 5) v)))
    (check-exn exn:fail? (lambda () (set-l (vector-lens 5) 9 v)))))
