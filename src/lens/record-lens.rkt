#lang racket/base

(provide
 record/lens
 record/lens-out)

(require
  "lens.rkt"
  racket/provide-syntax
  rebellion/type/record
  (for-syntax racket/base
              racket/list
              racket/syntax
              syntax/parse
              rebellion/type/record/binding))

(define-syntax (record/lens stx)
  (syntax-parse stx
    [(_ name:id (field:id ...))
     (define fields (sort (syntax->list #'(field ...)) symbol<? #:key syntax-e))
     (define (field-accessor f) (format-id f "~a-~a" #'name f #:subs? #true))
     (define (field-keyword f) (string->keyword (symbol->string (syntax-e f))))
     ;; The rebuild passes every field in rebellion's sorted order: the changed
     ;; one takes the new value, the rest are read from the record.
     (define (rebuild-args f)
       (append*
        (for/list ([g (in-list fields)])
          (list (field-keyword g)
                (if (eq? (syntax-e f) (syntax-e g))
                    #'new-value
                    #`(#,(field-accessor g) instance))))))
     (with-syntax ([(lens-name ...)
                    (for/list ([f (in-list fields)])
                      (format-id f "~a->~a" #'name f))]
                   [(setter ...)
                    (for/list ([f (in-list fields)])
                      (with-syntax ([(arg ...) (rebuild-args f)])
                        #`(lambda (new-value instance) (name arg ...))))]
                   [(accessor ...)
                    (for/list ([f (in-list fields)]) (field-accessor f))])
       #'(begin
           (define-record-type name (field ...))
           (define lens-name (lens accessor setter))
           ...))]))

(define-provide-syntax record/lens-out
  (lambda (stx)
    (syntax-parse stx
      [(_ record:record-id)
       (with-syntax ([(lens-name ...)
                      (for/list ([f (in-list (syntax->list #'(record.field ...)))])
                        (format-id f "~a->~a" #'record f))])
         #'(combine-out (record-out record) lens-name ...))])))


(module+ test
  (require
    rackunit
    racket/match
    (only-in rebellion/type/record/descriptor record-descriptor?)
    "lens.rkt")

  (record/lens person (name age))
  (record/lens team (leader))

  (define alice (person #:name "Alice" #:age 30))

  (test-case "record/lens: should define the record type with rebellion's bindings when the form declares a name and fields"
    ;; Given / When / Then
    (check-equal? (person-name (person #:name "Alice" #:age 30)) "Alice")
    (check-equal? (person-age alice) 30)
    (check-true (person? alice))
    (check-equal? (match alice [(person #:age a) a]) 30)
    (check-true (record-descriptor? descriptor:person)))

  (test-case "view-l: should return the field's stored value when a field lens views a record of the type"
    ;; Given / When / Then
    (check-equal? (view-l person->name alice) "Alice")
    (check-equal? (view-l person->age alice) 30))

  (test-case "set-l: should return a new record of the same type with the field replaced and the original unchanged when a field lens sets a value"
    ;; Given / When
    (define updated (set-l person->age 31 alice))

    ;; Then
    (check-true (person? updated))
    (check-equal? updated (person #:name "Alice" #:age 31))
    (check-equal? (person-name updated) "Alice")
    (check-equal? alice (person #:name "Alice" #:age 30)))

  (test-case "view-l: should return the value that was set when a field is viewed after setting"
    ;; Given / When / Then
    (check-equal? (view-l person->age (set-l person->age 31 alice)) 31))

  (test-case "set-l: should leave the record equal to itself when a field is set to the value just viewed"
    ;; Given / When / Then
    (check-equal? (set-l person->name (view-l person->name alice) alice)
                  (person #:name "Alice" #:age 30))
    (check-equal? (set-l person->name (view-l person->name alice) alice)
                  alice))

  (test-case "set-l: should keep only the later value when a field is set twice"
    ;; Given / When / Then
    (check-equal? (set-l person->age 32 (set-l person->age 31 alice))
                  (person #:name "Alice" #:age 32))
    (check-equal? (set-l person->age 32 (set-l person->age 31 alice))
                  (set-l person->age 32 alice)))

  (test-case "over-l: should apply the function to the field's value when a field lens updates through a function"
    ;; Given / When / Then
    (check-equal? (over-l person->age add1 alice)
                  (person #:name "Alice" #:age 31)))

  (test-case "lens-compose: should view and set a nested field when a record lens is composed with another record lens"
    ;; Given
    (define squad (team #:leader alice))
    (define leader-name (lens-compose team->leader person->name))

    ;; When / Then
    (check-equal? (view-l leader-name squad) "Alice")
    (check-equal? (set-l leader-name "Bob" squad)
                  (team #:leader (person #:name "Bob" #:age 30)))))
