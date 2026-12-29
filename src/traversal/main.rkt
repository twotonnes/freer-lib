#lang racket/base

(provide
 (struct-out traversal)
 foci-t
 rebuild-t
 over-t
 set-t
 compose-traversal
 traversal-compose
 compose-lens-traversal
 compose-traversal-lens
 compose-prism-traversal
 compose-traversal-prism
 compose-iso-traversal
 compose-traversal-iso
 compose-lens-prism
 compose-prism-lens)

(require
 racket/list
 "../lens/main.rkt"
 "../iso/main.rkt"
 "../prism/main.rkt")

(struct traversal (foci rebuild) #:transparent)

;; Type: (-> Traversal Any (Listof Any))
(define (foci-t t s)
  ((traversal-foci t) s))

;; Type: (-> Traversal (Listof Any) Any Any)
(define (rebuild-t t vs s)
  ((traversal-rebuild t) vs s))

;; Type: (-> Traversal (-> Any Any) Any Any)
(define (over-t t f s)
  (rebuild-t t (map f (foci-t t s)) s))

;; Type: (-> Traversal Any Any Any)
(define (set-t t v s)
  (over-t t (lambda (_) v) s))

;; Splits vs into one chunk per count, in order. A too-short vs raises in
;; take; a too-long vs is truncated (misuse, spec requirement 6).
(define (split-counts vs counts)
  (if (null? counts)
      '()
      (cons (take vs (car counts))
            (split-counts (drop vs (car counts)) (cdr counts)))))

;; Type: (-> Traversal Traversal Traversal)
(define (compose-traversal inner outer)
  (traversal
   (lambda (s)
     (append-map (lambda (o) (foci-t inner o)) (foci-t outer s)))
   (lambda (vs s)
     (define outer-foci (foci-t outer s))
     (define counts (map (lambda (o) (length (foci-t inner o))) outer-foci))
     (define chunks (split-counts vs counts))
     (define new-outer (map (lambda (o chunk) (rebuild-t inner chunk o))
                            outer-foci chunks))
     (rebuild-t outer new-outer s))))

(define-syntax-rule (traversal-compose t1 t2 ...)
  (foldl compose-traversal t1 (list t2 ...)))

;; Type: (-> Lens Traversal Traversal)
(define (compose-lens-traversal inner outer)
  (traversal
   (lambda (s)
     (map (lambda (o) (view-l inner o)) (foci-t outer s)))
   (lambda (vs s)
     (rebuild-t outer
                (map (lambda (o v) (set-l inner v o)) (foci-t outer s) vs)
                s))))

;; Type: (-> Traversal Lens Traversal)
(define (compose-traversal-lens inner outer)
  (traversal
   (lambda (s)
     (foci-t inner (view-l outer s)))
   (lambda (vs s)
     (set-l outer (rebuild-t inner vs (view-l outer s)) s))))

;; Type: (-> Prism Traversal Traversal)
(define (compose-prism-traversal inner outer)
  (traversal
   (lambda (s)
     (append-map (lambda (o)
                   (define m (preview-p inner o))
                   (if (eq? m no-match) '() (list m)))
                 (foci-t outer s)))
   (lambda (vs s)
     (define outer-foci (foci-t outer s))
     (define counts
       (map (lambda (o)
              (if (eq? (preview-p inner o) no-match) 0 1))
            outer-foci))
     (define chunks (split-counts vs counts))
     (define new-outer
       (map (lambda (o chunk)
              (if (eq? (preview-p inner o) no-match)
                  o
                  (review-p inner (car chunk))))
            outer-foci chunks))
     (rebuild-t outer new-outer s))))

;; Type: (-> Traversal Prism Traversal)
(define (compose-traversal-prism inner outer)
  (traversal
   (lambda (s)
     (define m (preview-p outer s))
     (if (eq? m no-match) '() (foci-t inner m)))
   (lambda (vs s)
     (define m (preview-p outer s))
     (if (eq? m no-match)
         s
         (review-p outer (rebuild-t inner vs m))))))

;; Type: (-> Iso Traversal Traversal)
(define (compose-iso-traversal inner outer)
  (traversal
   (lambda (s)
     (map (lambda (o) (iso-to inner o)) (foci-t outer s)))
   (lambda (vs s)
     (rebuild-t outer (map (lambda (v) (iso-from inner v)) vs) s))))

;; Type: (-> Traversal Iso Traversal)
(define (compose-traversal-iso inner outer)
  (traversal
   (lambda (s)
     (foci-t inner (iso-to outer s)))
   (lambda (vs s)
     (iso-from outer (rebuild-t inner vs (iso-to outer s))))))

;; Type: (-> Lens Prism Traversal)
(define (compose-lens-prism inner outer)
  (traversal
   (lambda (s)
     (define m (preview-p outer s))
     (if (eq? m no-match) '() (list (view-l inner m))))
   (lambda (vs s)
     (define m (preview-p outer s))
     (if (eq? m no-match)
         s
         (review-p outer (set-l inner (car vs) m))))))

;; Type: (-> Prism Lens Traversal)
(define (compose-prism-lens inner outer)
  (traversal
   (lambda (s)
     (define m (preview-p inner (view-l outer s)))
     (if (eq? m no-match) '() (list m)))
   (lambda (vs s)
     (define v (view-l outer s))
     (define m (preview-p inner v))
     (if (eq? m no-match)
         s
         (set-l outer (review-p inner (car vs)) s)))))

(module+ test
  (require
   rackunit)

  ;; Fixtures (test plan, Fixture section).
  (define list-t
    (traversal (lambda (s) s)
               (lambda (vs s) vs)))
  (define cars-t
    (traversal (lambda (s) (map car s))
               (lambda (vs s) (map (lambda (v p) (cons v (cdr p))) vs s))))
  (define left (lens first (lambda (nv s) (list-set s 0 nv))))
  (struct none () #:transparent)
  (struct some (value) #:transparent)
  (define some-prism
    (prism (lambda (s) (if (some? s) (some-value s) no-match))
           (lambda (v) (some v))))
  (define double (iso (lambda (x) (* 2 x)) (lambda (y) (/ y 2))))
  (define vector-list (iso vector->list list->vector))

  ;; Case 1 (AC-1).
  (test-case "traversal: should build a traversal whose foci-t applies the foci function and whose rebuild-t applies the rebuild function when the constructor is called with both"
    (check-equal? (foci-t list-t '(1 2 3)) '(1 2 3))
    (check-equal? (rebuild-t list-t '(4 5 6) '(1 2 3)) '(4 5 6)))

  ;; Case 2 (AC-1).
  (test-case "foci-t: should return the foci in the foci function's order, and the empty list when nothing is focused"
    (check-equal? (foci-t cars-t '((1 . a) (2 . b))) '(1 2))
    (check-equal? (foci-t list-t '()) '()))

  ;; Case 3 (AC-3, requirement 6).
  (test-case "foci-t: should return the foci function's result without raising when the structure is a foreign value"
    (check-equal? (foci-t list-t 42) 42))

  ;; Case 4 (AC-2).
  (test-case "over-t: should apply the update function to every focus and rebuild when the structure has foci"
    (check-equal? (over-t list-t add1 '(1 2 3)) '(2 3 4)))

  ;; Case 5 (AC-2).
  (test-case "over-t, set-t: should return the structure unchanged when nothing is focused"
    (check-equal? (over-t list-t add1 '()) '())
    (check-equal? (set-t list-t 9 '()) '()))

  ;; Case 6 (AC-2).
  (test-case "set-t: should replace every focus with the given value"
    (check-equal? (set-t list-t 0 '(1 2 3)) '(0 0 0)))

  ;; Case 7 (AC-4, requirement 7).
  (test-case "foci-t, rebuild-t: should obey the four traversal laws for a sample traversal over every fixture structure"
    (for ([t (list list-t cars-t)]
          [s (list '(1 2 3) '((1 . a) (2 . b)))])
      (define vs (foci-t t s))
      (define vs7 (map (lambda (_) 7) vs))
      (check-equal? (rebuild-t t vs s) s)
      (check-equal? (foci-t t (rebuild-t t vs7 s)) vs7)
      (check-equal? (rebuild-t t vs7 (rebuild-t t vs s)) (rebuild-t t vs7 s)))
    (check-equal? (foci-t cars-t '((9 . a) (8 . b))) '(9 8)))

  ;; Case 8 (AC-5).
  (test-case "over-t: should return the structure unchanged when the update function is the identity, for every structure"
    (check-equal? (over-t list-t (lambda (x) x) '(1 2 3)) '(1 2 3))
    (check-equal? (over-t list-t (lambda (x) x) '()) '())
    (check-equal? (over-t cars-t (lambda (x) x) '((1 . a) (2 . b))) '((1 . a) (2 . b))))

  ;; Case 9 (AC-5).
  (test-case "set-t: should return a list holding the set value once per focus when viewed after setting"
    (check-equal? (foci-t list-t (set-t list-t 7 '(1 2 3))) '(7 7 7)))

  ;; Case 10 (AC-5).
  (test-case "set-t: should keep only the later value when set twice"
    (check-equal? (set-t list-t 2 (set-t list-t 1 '(1 2 3)))
                  (set-t list-t 2 '(1 2 3))))

  ;; Case 11 (AC-6).
  (test-case "compose-traversal: should focus the inner foci of each outer focus in order and rebuild through both parts"
    (define tt (compose-traversal list-t list-t))
    (check-equal? (foci-t tt '((1 2) (3 4))) '(1 2 3 4))
    (check-equal? (rebuild-t tt '(9 8 7 6) '((1 2) (3 4))) '((9 8) (7 6)))
    (define tc (compose-traversal cars-t list-t))
    (check-equal? (foci-t tc '(((1 . a) (2 . b)) ((3 . c)))) '(1 2 3))
    (check-equal? (rebuild-t tc '(9 8 7) '(((1 . a) (2 . b)) ((3 . c))))
                  '(((9 . a) (8 . b)) ((7 . c)))))

  ;; Case 12 (AC-6).
  (test-case "traversal-compose: should chain three traversals when given three"
    (define chained (traversal-compose list-t list-t list-t))
    (check-equal? (foci-t chained '(((1 2)) ((3 4)))) '(1 2 3 4))
    (check-equal? (rebuild-t chained '(9 8 7 6) '(((1 2)) ((3 4)))) '(((9 8)) ((7 6)))))

  ;; Case 13 (AC-6).
  (test-case "compose-traversal: should obey the four traversal laws when both parts obey them"
    (define tt (compose-traversal list-t list-t))
    (define s '((1 2) (3 4)))
    (define vs (foci-t tt s))
    (define vs9 (map (lambda (_) 9) vs))
    (check-equal? (rebuild-t tt vs s) s)
    (check-equal? (foci-t tt (rebuild-t tt vs9 s)) vs9)
    (check-equal? (rebuild-t tt vs9 (rebuild-t tt vs s)) (rebuild-t tt vs9 s)))

  ;; Case 14 (AC-7).
  (test-case "compose-lens-traversal: should view each outer focus through the lens and rebuild each back through it"
    (define lt (compose-lens-traversal left list-t))
    (check-equal? (foci-t lt '((1 2) (3 4))) '(1 3))
    (check-equal? (rebuild-t lt '(9 8) '((1 2) (3 4))) '((9 2) (8 4))))

  ;; Case 15 (AC-7).
  (test-case "compose-traversal-lens: should focus inside the lens view and rebuild back through the lens"
    (define tl (compose-traversal-lens list-t left))
    (check-equal? (foci-t tl '((1 2 3) x)) '(1 2 3))
    (check-equal? (rebuild-t tl '(9 8 7) '((1 2 3) x)) '((9 8 7) x)))

  ;; Case 16 (AC-7).
  (test-case "compose-iso-traversal: should convert each focus toward the traversal and back"
    (define it (compose-iso-traversal double list-t))
    (check-equal? (foci-t it '(1 2 3)) '(2 4 6))
    (check-equal? (rebuild-t it '(10 20 30) '(1 2 3)) '(5 10 15)))

  ;; Case 17 (AC-7).
  (test-case "compose-traversal-iso: should convert the structure, focus inside the converted value, and convert back"
    (define ti (compose-traversal-iso list-t vector-list))
    (check-equal? (foci-t ti '#(1 2 3)) '(1 2 3))
    (check-equal? (rebuild-t ti '(4 5 6) '#(1 2 3)) '#(4 5 6)))

  ;; Case 18 (AC-7).
  (test-case "compose-lens-traversal, compose-traversal-lens, compose-iso-traversal, compose-traversal-iso: should obey the traversal laws when both parts obey theirs"
    (for ([t (list (compose-lens-traversal left list-t)
                   (compose-traversal-lens list-t left)
                   (compose-iso-traversal double list-t)
                   (compose-traversal-iso list-t vector-list))]
          [s (list '((1 2) (3 4)) '((1 2 3) x) '(1 2 3) '#(1 2 3))])
      (define vs (foci-t t s))
      (define vs9 (map (lambda (_) 9) vs))
      (check-equal? (rebuild-t t vs s) s)
      (check-equal? (foci-t t (rebuild-t t vs9 s)) vs9)))

  ;; Case 19 (AC-8).
  (test-case "compose-prism-traversal: should contribute no foci for an outer focus that does not match and keep it unchanged on rebuild"
    (define pt (compose-prism-traversal some-prism list-t))
    (define s (list (some 1) (none) (some 3)))
    (check-equal? (foci-t pt s) '(1 3))
    (check-equal? (rebuild-t pt '(9 8) s) (list (some 9) (none) (some 8))))

  ;; Case 20 (AC-8).
  (test-case "compose-traversal-prism: should give zero foci and return the structure unchanged when the outer prism does not match"
    (define tp (compose-traversal-prism list-t some-prism))
    (check-equal? (foci-t tp (none)) '())
    (check-equal? (rebuild-t tp '() (none)) (none))
    (check-equal? (foci-t tp (some '(1 2 3))) '(1 2 3))
    (check-equal? (rebuild-t tp '(9 8 7) (some '(1 2 3))) (some '(9 8 7))))

  ;; Case 21 (AC-8).
  (test-case "compose-prism-traversal, compose-traversal-prism: should obey the traversal laws when both parts obey theirs, including on structures that do not match"
    (define pt (compose-prism-traversal some-prism list-t))
    (define tp (compose-traversal-prism list-t some-prism))
    (for ([t (list pt tp)]
          [s (list (list (some 1) (none) (some 3)) (some '(1 2 3)))])
      (define vs (foci-t t s))
      (define vs9 (map (lambda (_) 9) vs))
      (check-equal? (rebuild-t t vs s) s)
      (check-equal? (foci-t t (rebuild-t t vs9 s)) vs9))
    (check-equal? (rebuild-t pt '() (list (none))) (list (none)))
    (check-equal? (foci-t tp (none)) '()))

  ;; Case 22 (AC-9).
  (test-case "compose-lens-prism: should focus zero or one value and return the structure unchanged on no match"
    (define lp (compose-lens-prism left some-prism))
    (check-equal? (foci-t lp (some '(1 2))) '(1))
    (check-equal? (foci-t lp (none)) '())
    (check-equal? (rebuild-t lp '(9) (some '(1 2))) (some '(9 2)))
    (check-equal? (rebuild-t lp '() (none)) (none))
    (check-equal? (over-t lp add1 (some '(1 2))) (some '(2 2)))
    (check-equal? (over-t lp add1 (none)) (none)))

  ;; Case 23 (AC-9).
  (test-case "compose-prism-lens: should focus zero or one value and return the structure unchanged on no match, with the parts swapped"
    (define pl (compose-prism-lens some-prism left))
    (check-equal? (foci-t pl (list (some 5) 'x)) '(5))
    (check-equal? (foci-t pl (list '(1 2) 'x)) '())
    (check-equal? (rebuild-t pl '(9) (list (some 5) 'x)) (list (some 9) 'x))
    (check-equal? (rebuild-t pl '() (list '(1 2) 'x)) (list '(1 2) 'x)))

  ;; Case 24 (AC-9).
  (test-case "compose-lens-prism, compose-prism-lens: should obey the traversal laws when both parts obey theirs, on matched and unmatched structures"
    (define lp (compose-lens-prism left some-prism))
    (define pl (compose-prism-lens some-prism left))
    (for ([t (list lp pl)]
          [s (list (some '(1 2)) (list (some 5) 'x))])
      (define vs (foci-t t s))
      (define vs9 (map (lambda (_) 9) vs))
      (check-equal? (rebuild-t t vs s) s)
      (check-equal? (foci-t t (rebuild-t t vs9 s)) vs9))
    (check-equal? (rebuild-t lp '() (none)) (none))
    (check-equal? (foci-t pl (list '(1 2) 'x)) '())))
