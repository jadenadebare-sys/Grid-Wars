;; Turn-Based Strategy Game Smart Contract
;; A simple and robust implementation

;; ===========================================
;; CONSTANTS AND ERROR CODES
;; ===========================================

(define-constant CONTRACT-OWNER tx-sender)
(define-constant BOARD-SIZE u8)
(define-constant MAX-PLAYERS u4)
(define-constant MIN-PLAYERS u2)

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-GAME-NOT-FOUND (err u101))
(define-constant ERR-GAME-FULL (err u102))
(define-constant ERR-GAME-ALREADY-STARTED (err u103))
(define-constant ERR-GAME-NOT-STARTED (err u104))
(define-constant ERR-NOT-PLAYER-TURN (err u105))
(define-constant ERR-INVALID-MOVE (err u106))
(define-constant ERR-INSUFFICIENT-PLAYERS (err u108))
(define-constant ERR-PLAYER-ALREADY-JOINED (err u109))
(define-constant ERR-NOT-GAME-CREATOR (err u114))
(define-constant ERR-INVALID-GAME-CONFIG (err u115))

;; Game states
(define-constant GAME-STATE-WAITING u0)
(define-constant GAME-STATE-ACTIVE u1)
(define-constant GAME-STATE-ENDED u2)

;; ===========================================
;; DATA STRUCTURES
;; ===========================================

;; Simplified game structure
(define-map games
    { game-id: uint }
    {
        creator: principal,
        players: (list 4 principal),
        current-player: uint,
        game-state: uint,
        move-count: uint,
        winner: (optional principal),
        entry-fee: uint,
        prize-pool: uint
    }
)

;; Player positions on board (simplified approach)
(define-map player-positions
    { game-id: uint, player: principal }
    {
        position: uint,
        active: bool
    }
)

;; Player statistics
(define-map player-stats
    { player: principal }
    {
        games-played: uint,
        total-moves: uint,
        games-won: uint
    }
)

;; ===========================================
;; DATA VARIABLES
;; ===========================================

(define-data-var next-game-id uint u1)
(define-data-var contract-paused bool false)
(define-data-var min-entry-fee uint u1000000) ;; 1 STX
(define-data-var max-entry-fee uint u100000000) ;; 100 STX
(define-data-var platform-fee-rate uint u500) ;; 5%

;; ===========================================
;; UTILITY FUNCTIONS
;; ===========================================

;; Check if contract is paused
(define-private (is-contract-paused)
    (var-get contract-paused)
)

;; Calculate Manhattan distance between positions
(define-private (manhattan-distance (from uint) (to uint))
    (let
        (
            (from-x (/ from BOARD-SIZE))
            (from-y (mod from BOARD-SIZE))
            (to-x (/ to BOARD-SIZE))
            (to-y (mod to BOARD-SIZE))
            (dx (if (>= from-x to-x) (- from-x to-x) (- to-x from-x)))
            (dy (if (>= from-y to-y) (- from-y to-y) (- to-y from-y)))
        )
        (+ dx dy)
    )
)

;; Check if move is adjacent (distance = 1)
(define-private (is-adjacent-move (from uint) (to uint))
    (is-eq (manhattan-distance from to) u1)
)

;; Check if position is valid on 8x8 board
(define-private (is-valid-position (pos uint))
    (< pos u64)
)

;; ===========================================
;; PRIVATE HELPER FUNCTIONS
;; ===========================================

;; Internal function to join game with validated data
(define-private (internal-join-game (game-key { game-id: uint }) (game-data {creator: principal, players: (list 4 principal), current-player: uint, game-state: uint, move-count: uint, winner: (optional principal), entry-fee: uint, prize-pool: uint}) (player principal))
    (let
        (
            (current-players (get players game-data))
            (player-count (len current-players))
            (entry-fee (get entry-fee game-data))
        )
        (begin
            ;; Validate
            (asserts! (not (is-contract-paused)) ERR-NOT-AUTHORIZED)
            (asserts! (is-eq (get game-state game-data) GAME-STATE-WAITING) ERR-GAME-ALREADY-STARTED)
            (asserts! (< player-count MAX-PLAYERS) ERR-GAME-FULL)
            (asserts! (is-none (index-of current-players player)) ERR-PLAYER-ALREADY-JOINED)
            
            ;; Handle entry fee
            (if (> entry-fee u0)
                (try! (stx-transfer? entry-fee player (as-contract tx-sender)))
                true
            )
            
            ;; Add player based on current count
            (let
                (
                    (new-players 
                        (if (is-eq player-count u1)
                            (list (unwrap-panic (element-at current-players u0)) player)
                            (if (is-eq player-count u2)
                                (list 
                                    (unwrap-panic (element-at current-players u0)) 
                                    (unwrap-panic (element-at current-players u1)) 
                                    player
                                )
                                (list 
                                    (unwrap-panic (element-at current-players u0)) 
                                    (unwrap-panic (element-at current-players u1)) 
                                    (unwrap-panic (element-at current-players u2)) 
                                    player
                                )
                            )
                        )
                    )
                )
                ;; Update game
                (map-set games
                    game-key
                    (merge game-data {
                        players: new-players,
                        prize-pool: (+ (get prize-pool game-data) entry-fee)
                    })
                )
            )
            
            ;; Set player's initial position based on player number
            (let
                (
                    (initial-pos (if (is-eq player-count u1) u7
                                 (if (is-eq player-count u2) u56 u63)))
                )
                (map-set player-positions
                    (merge game-key { player: player })
                    { position: initial-pos, active: true }
                )
            )
            
            (ok true)
        )
    )
)

;; Internal function to start game with validated data
(define-private (internal-start-game (game-key { game-id: uint }) (game-data {creator: principal, players: (list 4 principal), current-player: uint, game-state: uint, move-count: uint, winner: (optional principal), entry-fee: uint, prize-pool: uint}) (caller principal))
    (let
        (
            (player-count (len (get players game-data)))
        )
        (begin
            ;; Validate
            (asserts! (not (is-contract-paused)) ERR-NOT-AUTHORIZED)
            (asserts! (is-eq (get creator game-data) caller) ERR-NOT-GAME-CREATOR)
            (asserts! (is-eq (get game-state game-data) GAME-STATE-WAITING) ERR-GAME-ALREADY-STARTED)
            (asserts! (>= player-count MIN-PLAYERS) ERR-INSUFFICIENT-PLAYERS)
            
            ;; Start game
            (map-set games
                game-key
                (merge game-data { game-state: GAME-STATE-ACTIVE })
            )
            
            (ok true)
        )
    )
)

;; Internal function to make move with validated data
(define-private (internal-make-move (game-key { game-id: uint }) (game-data {creator: principal, players: (list 4 principal), current-player: uint, game-state: uint, move-count: uint, winner: (optional principal), entry-fee: uint, prize-pool: uint}) (player principal) (to-position uint))
    (let
        (
            (player-key (merge game-key { player: player }))
            (player-data (unwrap! (map-get? player-positions player-key) ERR-NOT-AUTHORIZED))
            (current-pos (get position player-data))
            (players (get players game-data))
            (current-player-index (- (get current-player game-data) u1))
            (current-player (unwrap-panic (element-at players current-player-index)))
        )
        (begin
            ;; Validate game state and turn
            (asserts! (not (is-contract-paused)) ERR-NOT-AUTHORIZED)
            (asserts! (is-eq (get game-state game-data) GAME-STATE-ACTIVE) ERR-GAME-NOT-STARTED)
            (asserts! (is-eq player current-player) ERR-NOT-PLAYER-TURN)
            (asserts! (get active player-data) ERR-NOT-AUTHORIZED)
            
            ;; Validate move
            (asserts! (is-valid-position to-position) ERR-INVALID-MOVE)
            (asserts! (is-adjacent-move current-pos to-position) ERR-INVALID-MOVE)
            (asserts! (not (is-position-occupied (get game-id game-key) to-position)) ERR-INVALID-MOVE)
            
            ;; Execute move
            (map-set player-positions
                player-key
                (merge player-data { position: to-position })
            )
            
            ;; Update game state
            (let
                (
                    (next-player (if (>= (+ current-player-index u1) (len players)) u1 (+ (get current-player game-data) u1)))
                    (new-move-count (+ (get move-count game-data) u1))
                )
                (map-set games
                    game-key
                    (merge game-data {
                        current-player: next-player,
                        move-count: new-move-count
                    })
                )
            )
            
            ;; Check for win condition
            (try! (check-win-condition (get game-id game-key)))
            
            (ok true)
        )
    )
)

;; ===========================================
;; GAME MANAGEMENT FUNCTIONS
;; ===========================================

;; Create a new game
(define-public (create-game (entry-fee uint))
    (let
        (
            (game-id (var-get next-game-id))
        )
        (begin
            ;; Validate input
            (asserts! (not (is-contract-paused)) ERR-NOT-AUTHORIZED)
            (asserts! (and (>= entry-fee (var-get min-entry-fee)) (<= entry-fee (var-get max-entry-fee))) ERR-INVALID-GAME-CONFIG)
            
            ;; Create game
            (map-set games
                { game-id: game-id }
                {
                    creator: tx-sender,
                    players: (list tx-sender),
                    current-player: u1,
                    game-state: GAME-STATE-WAITING,
                    move-count: u0,
                    winner: none,
                    entry-fee: entry-fee,
                    prize-pool: u0
                }
            )
            
            ;; Set creator's initial position (corner)
            (map-set player-positions
                { game-id: game-id, player: tx-sender }
                { position: u0, active: true }
            )
            
            ;; Increment counter
            (var-set next-game-id (+ game-id u1))
            
            (ok game-id)
        )
    )
)

;; Join an existing game
(define-public (join-game (game-id uint))
    (let
        (
            (game-key { game-id: game-id })
            (game-data (unwrap! (map-get? games game-key) ERR-GAME-NOT-FOUND))
        )
        (internal-join-game game-key game-data tx-sender)
    )
)

;; Start a game
(define-public (start-game (game-id uint))
    (let
        (
            (game-key { game-id: game-id })
            (game-data (unwrap! (map-get? games game-key) ERR-GAME-NOT-FOUND))
        )
        (internal-start-game game-key game-data tx-sender)
    )
)

;; Make a move with explicit input validation
(define-public (make-move (game-id uint) (to-position uint))
    (let
        (
            (game-key { game-id: game-id })
            (game-data (unwrap! (map-get? games game-key) ERR-GAME-NOT-FOUND))
        )
        (begin
            ;; Explicit bounds checking for to-position to satisfy static analyzer
            (asserts! (< to-position u64) ERR-INVALID-MOVE)
            
            ;; Call internal function with validated position
            (internal-make-move game-key game-data tx-sender to-position)
        )
    )
)

;; ===========================================
;; GAME PLAY HELPER FUNCTIONS
;; ===========================================

;; Check if position is occupied by any player
(define-private (is-position-occupied (game-id uint) (pos uint))
    (let
        (
            (game-data (unwrap-panic (map-get? games { game-id: game-id })))
            (players (get players game-data))
        )
        (check-players-at-position game-id players pos)
    )
)

;; Helper to check if any player occupies a position
(define-private (check-players-at-position (game-id uint) (players (list 4 principal)) (pos uint))
    (let
        (
            (player1 (element-at players u0))
            (player2 (element-at players u1))
            (player3 (element-at players u2))
            (player4 (element-at players u3))
        )
        (or
            (and (is-some player1) (is-player-at-position game-id (unwrap-panic player1) pos))
            (and (is-some player2) (is-player-at-position game-id (unwrap-panic player2) pos))
            (and (is-some player3) (is-player-at-position game-id (unwrap-panic player3) pos))
            (and (is-some player4) (is-player-at-position game-id (unwrap-panic player4) pos))
        )
    )
)

;; Check if specific player is at position
(define-private (is-player-at-position (game-id uint) (player principal) (pos uint))
    (let
        (
            (player-data (map-get? player-positions { game-id: game-id, player: player }))
        )
        (if (is-some player-data)
            (is-eq (get position (unwrap-panic player-data)) pos)
            false
        )
    )
)

;; Check win condition (reach opposite corner)
(define-private (check-win-condition (game-id uint))
    (let
        (
            (game-data (unwrap! (map-get? games { game-id: game-id }) ERR-GAME-NOT-FOUND))
            (players (get players game-data))
        )
        (begin
            ;; Check each player for win condition
            (if (check-player-win game-id (unwrap-panic (element-at players u0)) u63)
                (try! (end-game game-id (unwrap-panic (element-at players u0))))
                (if (and (>= (len players) u2) (check-player-win game-id (unwrap-panic (element-at players u1)) u0))
                    (try! (end-game game-id (unwrap-panic (element-at players u1))))
                    (if (and (>= (len players) u3) (check-player-win game-id (unwrap-panic (element-at players u2)) u7))
                        (try! (end-game game-id (unwrap-panic (element-at players u2))))
                        (if (and (>= (len players) u4) (check-player-win game-id (unwrap-panic (element-at players u3)) u56))
                            (try! (end-game game-id (unwrap-panic (element-at players u3))))
                            true
                        )
                    )
                )
            )
            (ok true)
        )
    )
)

;; Check if player reached target position
(define-private (check-player-win (game-id uint) (player principal) (target-pos uint))
    (let
        (
            (player-data (map-get? player-positions { game-id: game-id, player: player }))
        )
        (if (is-some player-data)
            (is-eq (get position (unwrap-panic player-data)) target-pos)
            false
        )
    )
)

;; End game with winner
(define-private (end-game (game-id uint) (winner principal))
    (let
        (
            (game-data (unwrap! (map-get? games { game-id: game-id }) ERR-GAME-NOT-FOUND))
            (prize-pool (get prize-pool game-data))
            (platform-fee (/ (* prize-pool (var-get platform-fee-rate)) u10000))
            (winner-prize (- prize-pool platform-fee))
        )
        (begin
            ;; Update game state
            (map-set games
                { game-id: game-id }
                (merge game-data {
                    game-state: GAME-STATE-ENDED,
                    winner: (some winner)
                })
            )
            
            ;; Transfer prize
            (if (> winner-prize u0)
                (try! (as-contract (stx-transfer? winner-prize tx-sender winner)))
                true
            )
            
            ;; Update stats
            (update-player-stats winner true)
            
            (ok true)
        )
    )
)

;; ===========================================
;; STATISTICS
;; ===========================================

;; Update player statistics
(define-private (update-player-stats (player principal) (won bool))
    (let
        (
            (current-stats (default-to 
                { games-played: u0, games-won: u0, total-moves: u0 }
                (map-get? player-stats { player: player })
            ))
        )
        (map-set player-stats
            { player: player }
            (merge current-stats {
                games-played: (+ (get games-played current-stats) u1),
                games-won: (if won (+ (get games-won current-stats) u1) (get games-won current-stats))
            })
        )
    )
)

;; ===========================================
;; READ-ONLY FUNCTIONS
;; ===========================================

;; Get game info
(define-read-only (get-game-info (game-id uint))
    (map-get? games { game-id: game-id })
)

;; Get player position
(define-read-only (get-player-position (game-id uint) (player principal))
    (map-get? player-positions { game-id: game-id, player: player })
)

;; Get player stats
(define-read-only (get-player-stats (player principal))
    (default-to 
        { games-played: u0, games-won: u0, total-moves: u0 }
        (map-get? player-stats { player: player })
    )
)

;; Get game count
(define-read-only (get-game-count)
    (- (var-get next-game-id) u1)
)

;; ===========================================
;; ADMIN FUNCTIONS
;; ===========================================

;; Pause contract
(define-public (set-contract-pause (paused bool))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (var-set contract-paused paused)
        (ok true)
    )
)

;; Update platform fee
(define-public (set-platform-fee-rate (new-rate uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (asserts! (<= new-rate u1000) ERR-INVALID-GAME-CONFIG)
        (var-set platform-fee-rate new-rate)
        (ok true)
    )
)

;; Update fee limits
(define-public (set-entry-fee-limits (min-fee uint) (max-fee uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (asserts! (< min-fee max-fee) ERR-INVALID-GAME-CONFIG)
        (var-set min-entry-fee min-fee)
        (var-set max-entry-fee max-fee)
        (ok true)
    )
)