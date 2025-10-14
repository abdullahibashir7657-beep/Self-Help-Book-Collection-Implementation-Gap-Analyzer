;; title: atomic-habits-abandonment-irony-detector
;; version: 1.0.0
;; summary: Tracks the meta-failure of not finishing books about building consistent habits
;; description: A comprehensive irony detection system that monitors habit streak failures vs self-help book purchases

;; traits
;;

;; token definitions
;;

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u200))
(define-constant ERR_INVALID_INPUT (err u201))
(define-constant ERR_USER_NOT_FOUND (err u202))
(define-constant ERR_HABIT_NOT_FOUND (err u203))
(define-constant ERR_BOOK_NOT_FOUND (err u204))
(define-constant MAX_HABIT_STREAK u365) ;; Maximum trackable streak
(define-constant HIGH_IRONY_THRESHOLD u75) ;; 75% irony score considered high
(define-constant CRITICAL_IRONY_THRESHOLD u90) ;; 90% irony score considered critical
(define-constant MINIMUM_BOOKS_FOR_IRONY u3) ;; Need at least 3 books to detect irony
(define-constant STREAK_FAILURE_PENALTY u10) ;; Points deducted per streak failure

;; data vars
(define-data-var total-habit-trackers uint u0)
(define-data-var global-book-purchases uint u0)
(define-data-var global-streak-failures uint u0)
(define-data-var global-irony-incidents uint u0)
(define-data-var contract-active bool true)

;; data maps
(define-map user-habit-profiles
  { user: principal }
  {
    total-habits-attempted: uint,
    active-habits: uint,
    abandoned-habits: uint,
    longest-streak: uint,
    current-streak: uint,
    total-streak-failures: uint,
    habit-books-purchased: uint,
    irony-score: uint,
    profile-created: uint,
    last-habit-activity: uint,
    consistency-rating: uint
  }
)

(define-map habit-tracking
  { user: principal, habit-id: uint }
  {
    habit-name: (string-ascii 100),
    category: (string-ascii 50),
    target-frequency: uint, ;; times per week
    current-streak: uint,
    longest-streak: uint,
    total-completions: uint,
    start-date: uint,
    last-completion: uint,
    status: (string-ascii 20), ;; "active", "paused", "abandoned"
    difficulty-level: uint,
    related-book: (optional uint)
  }
)

(define-map book-library
  { user: principal, book-id: uint }
  {
    title: (string-ascii 100),
    author: (string-ascii 50),
    category: (string-ascii 30),
    purchase-date: uint,
    completion-status: (string-ascii 20), ;; "reading", "completed", "abandoned"
    pages-read: uint,
    total-pages: uint,
    rating: uint,
    related-habits: (list 10 uint)
  }
)

(define-map streak-failures
  { user: principal, failure-id: uint }
  {
    habit-id: uint,
    failure-date: uint,
    streak-lost: uint,
    failure-reason: (string-ascii 100),
    irony-factor: uint, ;; How ironic this failure was (0-100)
    recovery-time: uint
  }
)

(define-map irony-incidents
  { user: principal, incident-id: uint }
  {
    incident-type: (string-ascii 50),
    description: (string-ascii 200),
    irony-level: uint,
    timestamp: uint,
    related-book: (optional uint),
    related-habit: (optional uint)
  }
)

(define-map daily-habit-logs
  { user: principal, date: uint, habit-id: uint }
  {
    completed: bool,
    completion-time: uint,
    difficulty-faced: uint,
    notes: (string-ascii 100)
  }
)

;; public functions

;; Initialize user habit tracking profile
(define-public (create-habit-profile)
  (let (
    (user tx-sender)
    (current-block stacks-block-height)
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (is-none (map-get? user-habit-profiles { user: user })) ERR_INVALID_INPUT)
    
    (map-set user-habit-profiles
      { user: user }
      {
        total-habits-attempted: u0,
        active-habits: u0,
        abandoned-habits: u0,
        longest-streak: u0,
        current-streak: u0,
        total-streak-failures: u0,
        habit-books-purchased: u0,
        irony-score: u0,
        profile-created: current-block,
        last-habit-activity: current-block,
        consistency-rating: u100
      }
    )
    (var-set total-habit-trackers (+ (var-get total-habit-trackers) u1))
    (ok u1)
  )
)

;; Add a new habit to track
(define-public (start-new-habit (habit-name (string-ascii 100)) (category (string-ascii 50)) (target-frequency uint) (difficulty-level uint) (related-book-id (optional uint)))
  (let (
    (user tx-sender)
    (current-block stacks-block-height)
    (user-data (unwrap! (map-get? user-habit-profiles { user: user }) ERR_USER_NOT_FOUND))
    (new-habit-count (+ (get total-habits-attempted user-data) u1))
    (habit-id new-habit-count)
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (and (<= difficulty-level u10) (> difficulty-level u0)) ERR_INVALID_INPUT)
    (asserts! (<= target-frequency u7) ERR_INVALID_INPUT) ;; Max 7 times per week
    
    ;; Create habit tracking entry
    (map-set habit-tracking
      { user: user, habit-id: habit-id }
      {
        habit-name: habit-name,
        category: category,
        target-frequency: target-frequency,
        current-streak: u0,
        longest-streak: u0,
        total-completions: u0,
        start-date: current-block,
        last-completion: u0,
        status: "active",
        difficulty-level: difficulty-level,
        related-book: related-book-id
      }
    )
    
    ;; Update user profile
    (map-set user-habit-profiles
      { user: user }
      (merge user-data {
        total-habits-attempted: new-habit-count,
        active-habits: (+ (get active-habits user-data) u1),
        last-habit-activity: current-block
      })
    )
    
    (ok habit-id)
  )
)

;; Log habit completion for a day
(define-public (log-habit-completion (habit-id uint) (completion-time uint) (difficulty-faced uint))
  (let (
    (user tx-sender)
    (current-block stacks-block-height)
    (today (/ current-block u144)) ;; Approximate daily blocks
    (habit-data (unwrap! (map-get? habit-tracking { user: user, habit-id: habit-id }) ERR_HABIT_NOT_FOUND))
    (new-streak (+ (get current-streak habit-data) u1))
    (new-longest (if (> new-streak (get longest-streak habit-data)) new-streak (get longest-streak habit-data)))
    (user-data (unwrap! (map-get? user-habit-profiles { user: user }) ERR_USER_NOT_FOUND))
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status habit-data) "active") ERR_INVALID_INPUT)
    (asserts! (<= difficulty-faced u10) ERR_INVALID_INPUT)
    
    ;; Update habit tracking
    (map-set habit-tracking
      { user: user, habit-id: habit-id }
      (merge habit-data {
        current-streak: new-streak,
        longest-streak: new-longest,
        total-completions: (+ (get total-completions habit-data) u1),
        last-completion: current-block
      })
    )
    
    ;; Log daily completion
    (map-set daily-habit-logs
      { user: user, date: today, habit-id: habit-id }
      {
        completed: true,
        completion-time: completion-time,
        difficulty-faced: difficulty-faced,
        notes: ""
      }
    )
    
    ;; Update user profile longest streak if needed
    (if (> new-streak (get longest-streak user-data))
      (map-set user-habit-profiles
        { user: user }
        (merge user-data {
          longest-streak: new-streak,
          last-habit-activity: current-block
        })
      )
      true
    )
    
    (ok new-streak)
  )
)

;; Record a streak failure
(define-public (record-streak-failure (habit-id uint) (failure-reason (string-ascii 100)) (recovery-time uint))
  (let (
    (user tx-sender)
    (current-block stacks-block-height)
    (habit-data (unwrap! (map-get? habit-tracking { user: user, habit-id: habit-id }) ERR_HABIT_NOT_FOUND))
    (user-data (unwrap! (map-get? user-habit-profiles { user: user }) ERR_USER_NOT_FOUND))
    (streak-lost (get current-streak habit-data))
    (failure-id (+ (get total-streak-failures user-data) u1))
    (irony-factor (calculate-irony-factor user habit-id streak-lost))
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (> (get current-streak habit-data) u0) ERR_INVALID_INPUT)
    
    ;; Reset habit streak
    (map-set habit-tracking
      { user: user, habit-id: habit-id }
      (merge habit-data {
        current-streak: u0
      })
    )
    
    ;; Log the failure
    (map-set streak-failures
      { user: user, failure-id: failure-id }
      {
        habit-id: habit-id,
        failure-date: current-block,
        streak-lost: streak-lost,
        failure-reason: failure-reason,
        irony-factor: irony-factor,
        recovery-time: recovery-time
      }
    )
    
    ;; Update user profile
    (let (
      (new-failures (+ (get total-streak-failures user-data) u1))
      (new-consistency (calculate-consistency-rating user new-failures))
      (new-irony-score (calculate-user-irony-score user))
    )
      (map-set user-habit-profiles
        { user: user }
        (merge user-data {
          total-streak-failures: new-failures,
          consistency-rating: new-consistency,
          irony-score: new-irony-score,
          last-habit-activity: current-block
        })
      )
    )
    
    ;; Update global stats
    (var-set global-streak-failures (+ (var-get global-streak-failures) u1))
    
    ;; Check for irony incidents
    (unwrap-panic (detect-irony-incident user habit-id irony-factor))
    
    (ok failure-id)
  )
)

;; Add a habit-related book to library
(define-public (add-book-to-library (title (string-ascii 100)) (author (string-ascii 50)) (category (string-ascii 30)) (total-pages uint))
  (let (
    (user tx-sender)
    (current-block stacks-block-height)
    (user-data (unwrap! (map-get? user-habit-profiles { user: user }) ERR_USER_NOT_FOUND))
    (new-book-count (+ (get habit-books-purchased user-data) u1))
    (book-id new-book-count)
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (> total-pages u0) ERR_INVALID_INPUT)
    
    ;; Add book to library
    (map-set book-library
      { user: user, book-id: book-id }
      {
        title: title,
        author: author,
        category: category,
        purchase-date: current-block,
        completion-status: "reading",
        pages-read: u0,
        total-pages: total-pages,
        rating: u0,
        related-habits: (list)
      }
    )
    
    ;; Update user profile
    (map-set user-habit-profiles
      { user: user }
      (merge user-data {
        habit-books-purchased: new-book-count
      })
    )
    
    ;; Update global stats
    (var-set global-book-purchases (+ (var-get global-book-purchases) u1))
    
    ;; Check for potential irony
    (unwrap-panic (check-book-purchase-irony user book-id))
    
    (ok book-id)
  )
)

;; Abandon a habit (the ultimate irony)
(define-public (abandon-habit (habit-id uint) (reason (string-ascii 100)))
  (let (
    (user tx-sender)
    (current-block stacks-block-height)
    (habit-data (unwrap! (map-get? habit-tracking { user: user, habit-id: habit-id }) ERR_HABIT_NOT_FOUND))
    (user-data (unwrap! (map-get? user-habit-profiles { user: user }) ERR_USER_NOT_FOUND))
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status habit-data) "active") ERR_INVALID_INPUT)
    
    ;; Mark habit as abandoned
    (map-set habit-tracking
      { user: user, habit-id: habit-id }
      (merge habit-data {
        status: "abandoned"
      })
    )
    
    ;; Update user profile
    (map-set user-habit-profiles
      { user: user }
      (merge user-data {
        active-habits: (- (get active-habits user-data) u1),
        abandoned-habits: (+ (get abandoned-habits user-data) u1),
        last-habit-activity: current-block
      })
    )
    
    ;; Create irony incident for abandoning a habit
    (unwrap-panic (create-abandonment-irony-incident user habit-id reason))
    
    (ok habit-id)
  )
)

;; read only functions

;; Get user habit profile
(define-read-only (get-user-habit-profile (user principal))
  (map-get? user-habit-profiles { user: user })
)

;; Get specific habit data
(define-read-only (get-habit-data (user principal) (habit-id uint))
  (map-get? habit-tracking { user: user, habit-id: habit-id })
)

;; Get user's irony score
(define-read-only (get-irony-score (user principal))
  (match (map-get? user-habit-profiles { user: user })
    user-data (ok (get irony-score user-data))
    ERR_USER_NOT_FOUND
  )
)

;; Get book from library
(define-read-only (get-book-data (user principal) (book-id uint))
  (map-get? book-library { user: user, book-id: book-id })
)

;; Get streak failure data
(define-read-only (get-streak-failure (user principal) (failure-id uint))
  (map-get? streak-failures { user: user, failure-id: failure-id })
)

;; Get global irony statistics
(define-read-only (get-global-irony-stats)
  (ok {
    total-trackers: (var-get total-habit-trackers),
    books-purchased: (var-get global-book-purchases),
    streak-failures: (var-get global-streak-failures),
    irony-incidents: (var-get global-irony-incidents),
    global-irony-ratio: (if (> (var-get global-book-purchases) u0)
                          (* (/ (var-get global-streak-failures) (var-get global-book-purchases)) u100)
                          u0)
  })
)

;; Get user's irony incidents
(define-read-only (get-irony-incidents (user principal) (incident-id uint))
  (map-get? irony-incidents { user: user, incident-id: incident-id })
)

;; private functions

;; Calculate irony factor for a streak failure
(define-private (calculate-irony-factor (user principal) (habit-id uint) (streak-lost uint))
  (let (
    (user-data (unwrap-panic (map-get? user-habit-profiles { user: user })))
    (habit-data (unwrap-panic (map-get? habit-tracking { user: user, habit-id: habit-id })))
    (books-owned (get habit-books-purchased user-data))
    (base-irony (* streak-lost u5)) ;; Base irony increases with streak length
  )
    (if (>= books-owned MINIMUM_BOOKS_FOR_IRONY)
      (+ base-irony (* books-owned u10)) ;; More books = higher irony
      base-irony
    )
  )
)

;; Calculate user's overall irony score
(define-private (calculate-user-irony-score (user principal))
  (let (
    (user-data (unwrap-panic (map-get? user-habit-profiles { user: user })))
    (failures (get total-streak-failures user-data))
    (books (get habit-books-purchased user-data))
    (abandoned (get abandoned-habits user-data))
  )
    (if (> books u0)
      (+ (* failures u15) (* abandoned u25) (* books u5))
      u0
    )
  )
)

;; Calculate consistency rating
(define-private (calculate-consistency-rating (user principal) (total-failures uint))
  (let (
    (user-data (unwrap-panic (map-get? user-habit-profiles { user: user })))
    (total-attempts (get total-habits-attempted user-data))
  )
    (if (> total-attempts u0)
      (- u100 (* (/ total-failures total-attempts) u100))
      u100
    )
  )
)

;; Detect irony incident
(define-private (detect-irony-incident (user principal) (habit-id uint) (irony-factor uint))
  (if (>= irony-factor HIGH_IRONY_THRESHOLD)
    (let (
      (user-data (unwrap-panic (map-get? user-habit-profiles { user: user })))
      (incident-count (+ (var-get global-irony-incidents) u1))
    )
      (map-set irony-incidents
        { user: user, incident-id: incident-count }
        {
          incident-type: "high-streak-failure-irony",
          description: "Failed to maintain habit despite owning multiple self-help books",
          irony-level: irony-factor,
          timestamp: stacks-block-height,
          related-book: none,
          related-habit: (some habit-id)
        }
      )
      (var-set global-irony-incidents incident-count)
      (ok true)
    )
    (ok false)
  )
)

;; Check for book purchase irony
(define-private (check-book-purchase-irony (user principal) (book-id uint))
  (let (
    (user-data (unwrap-panic (map-get? user-habit-profiles { user: user })))
    (recent-failures (get total-streak-failures user-data))
    (abandoned-count (get abandoned-habits user-data))
  )
    (if (and (> recent-failures u2) (> abandoned-count u1))
      (let (
        (incident-count (+ (var-get global-irony-incidents) u1))
      )
        (map-set irony-incidents
          { user: user, incident-id: incident-count }
          {
            incident-type: "book-purchase-while-failing",
            description: "Purchased another habit book while failing to maintain existing habits",
            irony-level: (+ (* recent-failures u10) (* abandoned-count u15)),
            timestamp: stacks-block-height,
            related-book: (some book-id),
            related-habit: none
          }
        )
        (var-set global-irony-incidents incident-count)
        (ok true)
      )
      (ok false)
    )
  )
)

;; Create abandonment irony incident
(define-private (create-abandonment-irony-incident (user principal) (habit-id uint) (reason (string-ascii 100)))
  (let (
    (user-data (unwrap-panic (map-get? user-habit-profiles { user: user })))
    (habit-data (unwrap-panic (map-get? habit-tracking { user: user, habit-id: habit-id })))
    (books-owned (get habit-books-purchased user-data))
    (incident-count (+ (var-get global-irony-incidents) u1))
    (irony-level (+ (* books-owned u20) (get longest-streak habit-data)))
  )
    (map-set irony-incidents
      { user: user, incident-id: incident-count }
      {
        incident-type: "habit-abandonment-irony",
        description: "Abandoned habit despite owning books about habit formation",
        irony-level: irony-level,
        timestamp: stacks-block-height,
        related-book: (get related-book habit-data),
        related-habit: (some habit-id)
      }
    )
    (var-set global-irony-incidents incident-count)
    (ok true)
  )
)

