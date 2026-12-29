#lang racket/base

(provide
 compose-optics)

(require
 multimethod
 "../lens/main.rkt"
 "../iso/main.rkt"
 "../prism/main.rkt"
 "../traversal/main.rkt")

(define-generic (compose-optics inner outer))

;; One instance per ordered pair, delegating to the named operation.
(define-instance ((compose-optics lens lens) inner outer)
  (compose-lens inner outer))
(define-instance ((compose-optics lens iso) inner outer)
  (compose-lens-iso inner outer))
(define-instance ((compose-optics lens prism) inner outer)
  (compose-lens-prism inner outer))
(define-instance ((compose-optics lens traversal) inner outer)
  (compose-lens-traversal inner outer))
(define-instance ((compose-optics iso lens) inner outer)
  (compose-iso-lens inner outer))
(define-instance ((compose-optics iso iso) inner outer)
  (compose-iso inner outer))
(define-instance ((compose-optics iso prism) inner outer)
  (compose-iso-prism inner outer))
(define-instance ((compose-optics iso traversal) inner outer)
  (compose-iso-traversal inner outer))
(define-instance ((compose-optics prism lens) inner outer)
  (compose-prism-lens inner outer))
(define-instance ((compose-optics prism iso) inner outer)
  (compose-prism-iso inner outer))
(define-instance ((compose-optics prism prism) inner outer)
  (compose-prism inner outer))
(define-instance ((compose-optics prism traversal) inner outer)
  (compose-prism-traversal inner outer))
(define-instance ((compose-optics traversal lens) inner outer)
  (compose-traversal-lens inner outer))
(define-instance ((compose-optics traversal iso) inner outer)
  (compose-traversal-iso inner outer))
(define-instance ((compose-optics traversal prism) inner outer)
  (compose-traversal-prism inner outer))
(define-instance ((compose-optics traversal traversal) inner outer)
  (compose-traversal inner outer))

(module+ test
  (require
   rackunit
   racket/list)

  ;; Fixtures (test plan, Fixture section). Note: multimethod's struct form is
  ;; in scope in this module and adds #:transparent itself, so the fixture
  ;; structs are written without the option.
  (define list-t
    (traversal (lambda (s) s)
               (lambda (vs s) vs)))
  (define left (lens first (lambda (nv s) (list-set s 0 nv))))
  (struct none ())
  (struct some (value))
  (define some-prism
    (prism (lambda (s) (if (some? s) (some-value s) no-match))
           (lambda (v) (some v))))
  (define double (iso (lambda (x) (* 2 x)) (lambda (y) (/ y 2))))
  (define vector-list (iso vector->list list->vector))
  (define maybe-iso
    (iso (lambda (s) (if (none? s) 'nothing (list 'just (some-value s))))
         (lambda (s) (if (eq? s 'nothing) (none) (some (cadr s))))))
  (define just-prism
    (prism (lambda (s) (if (and (pair? s) (eq? (car s) 'just)) (cadr s) no-match))
           (lambda (v) (list 'just v))))

  ;; Case 29 (AC-12): one check per ordered pair.
  (test-case "compose-optics: should compose each of the sixteen ordered pairs like the named operation for that pair"
    (check-equal? (foci-t (compose-optics list-t list-t) '((1 2) (3 4))) '(1 2 3 4))
    (check-equal? (foci-t (compose-optics left list-t) '((1 2) (3 4))) '(1 3))
    (check-equal? (foci-t (compose-optics list-t left) '((1 2 3) x)) '(1 2 3))
    (check-equal? (foci-t (compose-optics some-prism list-t) (list (some 1) (none))) '(1))
    (check-equal? (foci-t (compose-optics list-t some-prism) (some '(1 2))) '(1 2))
    (check-equal? (foci-t (compose-optics double list-t) '(1 2)) '(2 4))
    (check-equal? (foci-t (compose-optics list-t vector-list) '#(1 2)) '(1 2))
    (check-equal? (foci-t (compose-optics left some-prism) (some '(1 2))) '(1))
    (check-equal? (foci-t (compose-optics some-prism left) (list (some 5) 'x)) '(5))
    (check-equal? (view-l (compose-optics left left) '((1 2) (3 4))) 1)
    (check-equal? (view-l (compose-optics left vector-list) '#(1 2)) 1)
    (check-equal? (view-l (compose-optics double left) '(3 4)) 6)
    (check-equal? (iso-to (compose-optics double (iso add1 sub1)) 3) 8)
    (check-equal? (preview-p (compose-optics some-prism some-prism) (some (some 3))) 3)
    (check-equal? (preview-p (compose-optics just-prism maybe-iso) (some 3)) 3)
    (check-equal? (preview-p (compose-optics double some-prism) (some 3)) 6))

  ;; Case 30 (AC-12, requirement 15).
  (test-case "compose-optics: should raise an exception when given a value that is not an optic"
    (check-exn exn:fail? (lambda () (compose-optics left 42)))
    (check-exn exn:fail? (lambda () (compose-optics 42 42)))))
