#lang racket/base

(provide
 (struct-out prism)
 (struct-out no-match)
 preview-p
 review-p
 over-p
 set-p
 compose-prism
 prism-compose
 compose-prism-iso
 compose-iso-prism)

(require
 "../iso/main.rkt")

(struct prism (match build) #:transparent)

(struct no-match ())

;; Type: (-> Prism Any Any)
(define (preview-p p s)
  ((prism-match p) s))

;; Type: (-> Prism Any Any)
(define (review-p p v)
  ((prism-build p) v))

;; Type: (-> Prism (-> Any Any) Any Any)
(define (over-p p f s)
  (define a (preview-p p s))
  (if (eq? a no-match) s (review-p p (f a))))

;; Type: (-> Prism Any Any Any)
(define (set-p p v s)
  (over-p p (lambda (_) v) s))

;; Type: (-> Prism Prism Prism)
(define (compose-prism inner outer)
  (prism
    (lambda (s)
      (define m (preview-p outer s))
      (if (eq? m no-match) no-match (preview-p inner m)))
    (lambda (a) (review-p outer (review-p inner a)))))

(define-syntax-rule (prism-compose p1 p2 ...)
  (foldl compose-prism p1 (list p2 ...)))

;; Type: (-> Prism Iso Prism)
(define (compose-prism-iso inner outer)
  (prism (lambda (s) ((prism-match inner) (iso-to outer s)))
         (lambda (a) (iso-from outer ((prism-build inner) a)))))

;; Type: (-> Iso Prism Prism)
(define (compose-iso-prism inner outer)
  (prism
   (lambda (s)
     (define m ((prism-match outer) s))
     (if (eq? m no-match) no-match (iso-to inner m)))
   (lambda (a) ((prism-build outer) (iso-from inner a)))))

(module+ test
  (require
   rackunit
   "../iso/main.rkt")

  ;; Fixture (test plan, Fixture section).
  (struct none () #:transparent)
  (struct some (value) #:transparent)

  (define some-prism
    (prism (lambda (s) (if (some? s) (some-value s) no-match))
           (lambda (v) (some v))))

  (define double
    (iso (lambda (x) (* 2 x)) (lambda (y) (/ y 2))))

  (define maybe-iso
    (iso (lambda (s) (if (none? s) 'nothing (list 'just (some-value s))))
         (lambda (s) (if (eq? s 'nothing) (none) (some (cadr s))))))

  (define just-prism
    (prism (lambda (s) (if (and (pair? s) (eq? (car s) 'just)) (cadr s) no-match))
           (lambda (v) (list 'just v))))

  ;; Case 1 (AC-1).
  (test-case "prism: should build a prism whose preview applies the match function and whose review applies the build function when the constructor is called with both"
    (check-equal? (preview-p some-prism (some 1)) 1)
    (check-equal? (review-p some-prism 2) (some 2)))

  ;; Case 2 (AC-2).
  (test-case "preview-p: should return no-match when the structure does not match"
    (check-eq? (preview-p some-prism (none)) no-match))

  ;; Case 3 (AC-2).
  (test-case "preview-p: should return a focused #f as #f, not as no-match, when the focused value is #f"
    (check-equal? (preview-p some-prism (some #f)) #f)
    (check-false (eq? (preview-p some-prism (some #f)) no-match)))

  ;; Case 4 (AC-2).
  (test-case "no-match: should be distinct from every focused value the tests use when compared with eq? and equal?"
    (check-false (eq? no-match #f))
    (check-false (equal? no-match #f))
    (check-false (equal? no-match 1))
    (check-false (equal? no-match 'x))
    (check-false (equal? no-match (some 1))))

  ;; Case 5 (AC-2, requirement 7).
  (test-case "preview-p: should return no-match without raising when the structure is a foreign value"
    (check-eq? (preview-p some-prism 42) no-match))

  ;; Case 6 (AC-4).
  (test-case "over-p: should apply the update function to the focused value and rebuild when the structure matches"
    (check-equal? (over-p some-prism add1 (some 1)) (some 2)))

  ;; Case 7 (AC-4).
  (test-case "over-p: should return the structure unchanged when the structure does not match"
    (check-equal? (over-p some-prism add1 (none)) (none)))

  ;; Case 8 (AC-4).
  (test-case "set-p: should replace the focused value on match and return the structure unchanged on no match when a value is set"
    (check-equal? (set-p some-prism 9 (some 1)) (some 9))
    (check-equal? (set-p some-prism 9 (none)) (none)))

  ;; Case 9 (AC-3, build-then-view law).
  (test-case "review-p: should return the focused value when viewed after building, for every focused value tested (build-then-view law)"
    (for ([a (list 1 #f 'x (some 5))])
      (check-equal? (preview-p some-prism (review-p some-prism a)) a)))

  ;; Case 10 (AC-3, view-then-build law).
  (test-case "review-p: should return the original structure when a matched structure is viewed and rebuilt (view-then-build law)"
    (for ([s (list (some 1) (some #f))])
      (check-equal? (review-p some-prism (preview-p some-prism s)) s)))

  ;; Case 11 (AC-5, identity law).
  (test-case "over-p: should return the structure unchanged when the update function is the identity, for matched and unmatched structures"
    (for ([s (list (some 1) (none) 42)])
      (check-equal? (over-p some-prism (lambda (x) x) s) s)))

  ;; Case 12 (AC-5, view-after-set law).
  (test-case "set-p: should return the set value when viewed after setting, for a matched structure"
    (check-equal? (preview-p some-prism (set-p some-prism 7 (some 1))) 7))

  ;; Case 13 (AC-5, set-set law).
  (test-case "set-p: should keep only the later value when set twice, for matched and unmatched structures"
    (for ([s (list (some 1) (none))])
      (check-equal? (set-p some-prism 2 (set-p some-prism 1 s))
                    (set-p some-prism 2 s))))

  ;; Case 14 (AC-6).
  (test-case "compose-prism: should view and build through both prisms and propagate no-match from either part when two prisms are composed"
    (define inner (compose-prism some-prism some-prism))
    (check-equal? (preview-p inner (some (some 3))) 3)
    (check-eq? (preview-p inner (some 3)) no-match)
    (check-eq? (preview-p inner (none)) no-match)
    (check-equal? (review-p inner 5) (some (some 5))))

  ;; Case 15 (AC-6).
  (test-case "prism-compose: should chain three prisms when given three"
    (define chained (prism-compose some-prism some-prism some-prism))
    (check-equal? (preview-p chained (some (some (some 4)))) 4)
    (check-equal? (review-p chained 8) (some (some (some 8)))))

  ;; Case 16 (AC-6, laws of the composed prism).
  (test-case "compose-prism: should obey both prism laws when both parts obey them"
    (define inner (compose-prism some-prism some-prism))
    (for ([a (list 1 #f 'x)])
      (check-equal? (preview-p inner (review-p inner a)) a))
    (for ([s (list (some (some 3)) (some (some #f)) (some 1) (none))])
      (define a (preview-p inner s))
      (when (not (eq? a no-match))
        (check-equal? (review-p inner a) s))))

  ;; Case 17 (AC-7).
  (test-case "compose-iso-prism: should view and build through the iso and the prism and propagate no-match when an inner iso is composed with an outer prism"
    (define doubled-some (compose-iso-prism double some-prism))
    (check-equal? (preview-p doubled-some (some 3)) 6)
    (check-eq? (preview-p doubled-some (none)) no-match)
    (check-equal? (review-p doubled-some 6) (some 3)))

  ;; Case 18 (AC-7).
  (test-case "compose-prism-iso: should view and build through the prism and the iso and propagate no-match when an inner prism is composed with an outer iso"
    (define maybe-via-just (compose-prism-iso just-prism maybe-iso))
    (check-equal? (preview-p maybe-via-just (some 3)) 3)
    (check-eq? (preview-p maybe-via-just (none)) no-match)
    (check-equal? (review-p maybe-via-just 5) (some 5)))

  ;; Case 19 (AC-7, laws of the iso-composed prisms).
  (test-case "compose-iso-prism, compose-prism-iso: should obey both prism laws when both parts obey their laws"
    (define doubled-some (compose-iso-prism double some-prism))
    (define maybe-via-just (compose-prism-iso just-prism maybe-iso))
    (for ([a (list 1 2 3)])
      (check-equal? (preview-p doubled-some (review-p doubled-some a)) a))
    (for ([s (list (some 3) (none) 10)])
      (define a (preview-p doubled-some s))
      (when (not (eq? a no-match))
        (check-equal? (review-p doubled-some a) s)))
    (for ([a (list 1 'x #f)])
      (check-equal? (preview-p maybe-via-just (review-p maybe-via-just a)) a))
    (for ([s (list (some 3) (none) (some #f))])
      (define a (preview-p maybe-via-just s))
      (when (not (eq? a no-match))
        (check-equal? (review-p maybe-via-just a) s))))
  )
