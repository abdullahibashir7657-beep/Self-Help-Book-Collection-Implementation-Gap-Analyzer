;; title: motivational-quote-screenshot-to-action-ratio
;; version: 1.0.0
;; summary: Calculates the inverse relationship between inspirational content saved and actual life changes implemented
;; description: A comprehensive system for tracking the gap between motivational content consumption and real-world action implementation

;; traits
;;

;; token definitions
;;

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_INVALID_INPUT (err u101))
(define-constant ERR_USER_NOT_FOUND (err u102))
(define-constant ERR_INSUFFICIENT_DATA (err u103))
(define-constant MINIMUM_SCREENSHOTS_FOR_RATIO u5)
(define-constant MAX_ACHIEVEMENT_LEVEL u10)
(define-constant PERFECT_RATIO_THRESHOLD u80) ;; 80% action rate considered perfect
(define-constant POOR_RATIO_THRESHOLD u20) ;; 20% action rate considered poor

;; data vars
(define-data-var total-users uint u0)
(define-data-var global-screenshot-count uint u0)
(define-data-var global-action-count uint u0)
(define-data-var contract-active bool true)

;; data maps
(define-map user-profiles 
  { user: principal }
  {
    screenshots-saved: uint,
    actions-completed: uint,
    implementation-ratio: uint,
    achievement-level: uint,
    last-activity: uint,
    total-inspirational-content: uint,
    streak-days: uint,
    best-streak: uint,
    profile-created: uint
  }
)

(define-map screenshot-logs
  { user: principal, log-id: uint }
  {
    timestamp: uint,
    content-type: (string-ascii 50),
    source-platform: (string-ascii 20),
    category: (string-ascii 30),
    impact-score: uint
  }
)

(define-map action-logs
  { user: principal, action-id: uint }
  {
    timestamp: uint,
    action-type: (string-ascii 50),
    difficulty-level: uint,
    completion-time: uint,
    related-screenshot-id: (optional uint)
  }
)

(define-map achievement-badges
  { user: principal, badge-type: (string-ascii 30) }
  {
    earned-at: uint,
    description: (string-ascii 100),
    rarity-level: uint
  }
)

(define-map daily-stats
  { user: principal, date: uint }
  {
    screenshots-added: uint,
    actions-completed: uint,
    ratio-for-day: uint
  }
)

;; public functions

;; Initialize user profile
(define-public (create-user-profile)
  (let (
    (user tx-sender)
    (current-block stacks-block-height)
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (is-none (map-get? user-profiles { user: user })) ERR_INVALID_INPUT)
    
    (map-set user-profiles 
      { user: user }
      {
        screenshots-saved: u0,
        actions-completed: u0,
        implementation-ratio: u0,
        achievement-level: u1,
        last-activity: current-block,
        total-inspirational-content: u0,
        streak-days: u0,
        best-streak: u0,
        profile-created: current-block
      }
    )
    (var-set total-users (+ (var-get total-users) u1))
    (ok u1)
  )
)

;; Log a new motivational screenshot
(define-public (log-screenshot (content-type (string-ascii 50)) (source-platform (string-ascii 20)) (category (string-ascii 30)) (impact-score uint))
  (let (
    (user tx-sender)
    (current-block stacks-block-height)
    (user-data (unwrap! (map-get? user-profiles { user: user }) ERR_USER_NOT_FOUND))
    (new-screenshot-count (+ (get screenshots-saved user-data) u1))
    (log-id new-screenshot-count)
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (<= impact-score u100) ERR_INVALID_INPUT)
    
    ;; Update user profile
    (map-set user-profiles
      { user: user }
      (merge user-data {
        screenshots-saved: new-screenshot-count,
        last-activity: current-block,
        total-inspirational-content: (+ (get total-inspirational-content user-data) impact-score)
      })
    )
    
    ;; Log the screenshot
    (map-set screenshot-logs
      { user: user, log-id: log-id }
      {
        timestamp: current-block,
        content-type: content-type,
        source-platform: source-platform,
        category: category,
        impact-score: impact-score
      }
    )
    
    ;; Update global stats
    (var-set global-screenshot-count (+ (var-get global-screenshot-count) u1))
    
    ;; Check and award achievements
    (unwrap-panic (check-screenshot-achievements user new-screenshot-count))
    
    (ok log-id)
  )
)

;; Log a completed action
(define-public (record-action (action-type (string-ascii 50)) (difficulty-level uint) (completion-time uint) (related-screenshot-id (optional uint)))
  (let (
    (user tx-sender)
    (current-block stacks-block-height)
    (user-data (unwrap! (map-get? user-profiles { user: user }) ERR_USER_NOT_FOUND))
    (new-action-count (+ (get actions-completed user-data) u1))
    (new-ratio (calculate-implementation-ratio (get screenshots-saved user-data) new-action-count))
    (action-id new-action-count)
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (and (<= difficulty-level u10) (> difficulty-level u0)) ERR_INVALID_INPUT)
    
    ;; Update user profile with new ratio
    (map-set user-profiles
      { user: user }
      (merge user-data {
        actions-completed: new-action-count,
        implementation-ratio: new-ratio,
        last-activity: current-block
      })
    )
    
    ;; Log the action
    (map-set action-logs
      { user: user, action-id: action-id }
      {
        timestamp: current-block,
        action-type: action-type,
        difficulty-level: difficulty-level,
        completion-time: completion-time,
        related-screenshot-id: related-screenshot-id
      }
    )
    
    ;; Update global stats
    (var-set global-action-count (+ (var-get global-action-count) u1))
    
    ;; Check and award achievements
    (unwrap-panic (check-action-achievements user new-action-count new-ratio))
    
    (ok action-id)
  )
)

;; Update daily statistics
(define-public (update-daily-stats (screenshots-today uint) (actions-today uint))
  (let (
    (user tx-sender)
    (today (/ stacks-block-height u144)) ;; Approximate daily blocks
    (daily-ratio (if (> screenshots-today u0) 
                    (* (/ actions-today screenshots-today) u100)
                    u0))
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    
    (map-set daily-stats
      { user: user, date: today }
      {
        screenshots-added: screenshots-today,
        actions-completed: actions-today,
        ratio-for-day: daily-ratio
      }
    )
    (ok daily-ratio)
  )
)

;; read only functions

;; Get user profile information
(define-read-only (get-user-profile (user principal))
  (map-get? user-profiles { user: user })
)

;; Get user's implementation ratio
(define-read-only (get-implementation-ratio (user principal))
  (match (map-get? user-profiles { user: user })
    user-data (ok (get implementation-ratio user-data))
    ERR_USER_NOT_FOUND
  )
)

;; Get global statistics
(define-read-only (get-global-stats)
  (ok {
    total-users: (var-get total-users),
    global-screenshots: (var-get global-screenshot-count),
    global-actions: (var-get global-action-count),
    global-ratio: (if (> (var-get global-screenshot-count) u0)
                     (* (/ (var-get global-action-count) (var-get global-screenshot-count)) u100)
                     u0),
    contract-active: (var-get contract-active)
  })
)

;; Get screenshot log
(define-read-only (get-screenshot-log (user principal) (log-id uint))
  (map-get? screenshot-logs { user: user, log-id: log-id })
)

;; Get action log
(define-read-only (get-action-log (user principal) (action-id uint))
  (map-get? action-logs { user: user, action-id: action-id })
)

;; Get user achievements
(define-read-only (get-user-achievements (user principal))
  (let (
    (basic-badge (map-get? achievement-badges { user: user, badge-type: "basic-implementer" }))
    (advanced-badge (map-get? achievement-badges { user: user, badge-type: "action-master" }))
    (perfect-badge (map-get? achievement-badges { user: user, badge-type: "perfect-ratio" }))
  )
    (ok {
      basic-implementer: basic-badge,
      action-master: advanced-badge,
      perfect-ratio: perfect-badge
    })
  )
)

;; Get daily stats
(define-read-only (get-daily-stats (user principal) (date uint))
  (map-get? daily-stats { user: user, date: date })
)

;; private functions

;; Calculate implementation ratio
(define-private (calculate-implementation-ratio (screenshots uint) (actions uint))
  (if (>= screenshots MINIMUM_SCREENSHOTS_FOR_RATIO)
    (* (/ actions screenshots) u100)
    u0
  )
)

;; Check and award screenshot-based achievements
(define-private (check-screenshot-achievements (user principal) (screenshot-count uint))
  (begin
    ;; Award "Screenshot Collector" badge at 10 screenshots
    (if (and (is-eq screenshot-count u10) 
             (is-none (map-get? achievement-badges { user: user, badge-type: "collector" })))
      (map-set achievement-badges
        { user: user, badge-type: "collector" }
        {
          earned-at: stacks-block-height,
          description: "Collected 10 motivational screenshots",
          rarity-level: u1
        }
      )
      true
    )
    (ok true)
  )
)

;; Check and award action-based achievements
(define-private (check-action-achievements (user principal) (action-count uint) (ratio uint))
  (begin
    ;; Award "Basic Implementer" badge at first action
    (if (and (is-eq action-count u1)
             (is-none (map-get? achievement-badges { user: user, badge-type: "basic-implementer" })))
      (map-set achievement-badges
        { user: user, badge-type: "basic-implementer" }
        {
          earned-at: stacks-block-height,
          description: "Completed first action from inspiration",
          rarity-level: u2
        }
      )
      true
    )
    
    ;; Award "Action Master" badge at 25 actions
    (if (and (is-eq action-count u25)
             (is-none (map-get? achievement-badges { user: user, badge-type: "action-master" })))
      (map-set achievement-badges
        { user: user, badge-type: "action-master" }
        {
          earned-at: stacks-block-height,
          description: "Completed 25 inspired actions",
          rarity-level: u3
        }
      )
      true
    )
    
    ;; Award "Perfect Ratio" badge for maintaining high implementation rate
    (if (and (>= ratio PERFECT_RATIO_THRESHOLD)
             (>= action-count u10)
             (is-none (map-get? achievement-badges { user: user, badge-type: "perfect-ratio" })))
      (map-set achievement-badges
        { user: user, badge-type: "perfect-ratio" }
        {
          earned-at: stacks-block-height,
          description: "Maintained 80%+ implementation ratio",
          rarity-level: u5
        }
      )
      true
    )
    (ok true)
  )
)

