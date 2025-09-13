# Turn-Based Strategy Game Smart Contract

A blockchain-based turn-based strategy game implemented on the Stacks blockchain using Clarity smart contracts. Players compete to reach their target positions on an 8x8 board with optional entry fees and prize pools.

## Overview

This smart contract implements a multiplayer turn-based strategy game where players move across an 8x8 board trying to reach their designated target positions. The game supports 2-4 players per game session and includes features like entry fees, prize pools, and player statistics tracking.

## Game Rules

### Board Layout
- 8x8 grid board (64 positions total)
- Players start at designated corner positions:
  - Player 1: Position 0 (top-left), Target: Position 63 (bottom-right)
  - Player 2: Position 7 (top-right), Target: Position 0 (top-left)  
  - Player 3: Position 56 (bottom-left), Target: Position 7 (top-right)
  - Player 4: Position 63 (bottom-right), Target: Position 56 (bottom-left)

### Movement Rules
- Players can only move to adjacent positions (horizontal or vertical, not diagonal)
- No two players can occupy the same position
- Players must move within the valid board boundaries

### Win Condition
- First player to reach their designated target position wins
- Winner receives the entire prize pool minus platform fees

## Contract Features

### Core Functionality
- **Game Creation**: Create new games with configurable entry fees
- **Player Management**: Join games (up to 4 players per game)
- **Game Flow**: Start games and execute turn-based moves
- **Prize Distribution**: Automatic prize pool distribution to winners
- **Statistics Tracking**: Track player performance across games

### Security Features
- Input validation for all public functions
- Turn-based access control
- Contract pause functionality
- Platform fee management
- Entry fee limits

## Contract Constants

```clarity
BOARD-SIZE: 8x8 grid
MAX-PLAYERS: 4 players per game
MIN-PLAYERS: 2 players minimum to start
```

### Error Codes
- `ERR-NOT-AUTHORIZED (100)`: Unauthorized access
- `ERR-GAME-NOT-FOUND (101)`: Game does not exist
- `ERR-GAME-FULL (102)`: Game has reached maximum players
- `ERR-GAME-ALREADY-STARTED (103)`: Game is already in progress
- `ERR-GAME-NOT-STARTED (104)`: Game has not started yet
- `ERR-NOT-PLAYER-TURN (105)`: Not the current player's turn
- `ERR-INVALID-MOVE (106)`: Invalid move attempted
- `ERR-INSUFFICIENT-PLAYERS (108)`: Not enough players to start
- `ERR-PLAYER-ALREADY-JOINED (109)`: Player already in this game
- `ERR-NOT-GAME-CREATOR (114)`: Only game creator can perform this action
- `ERR-INVALID-GAME-CONFIG (115)`: Invalid game configuration

## Public Functions

### Game Management

#### `create-game (entry-fee uint)`
Creates a new game with specified entry fee.
- **Parameters**: `entry-fee` - STX amount required to join (must be within platform limits)
- **Returns**: Game ID on success
- **Access**: Any user

#### `join-game (game-id uint)`
Join an existing game that hasn't started yet.
- **Parameters**: `game-id` - ID of the game to join
- **Returns**: Success confirmation
- **Access**: Any user (must pay entry fee if set)

#### `start-game (game-id uint)`
Start a game that has sufficient players.
- **Parameters**: `game-id` - ID of the game to start
- **Returns**: Success confirmation
- **Access**: Game creator only

#### `make-move (game-id uint) (to-position uint)`
Make a move during active gameplay.
- **Parameters**: 
  - `game-id` - ID of the active game
  - `to-position` - Target position (0-63)
- **Returns**: Success confirmation
- **Access**: Current turn player only

### Administrative Functions

#### `set-contract-pause (paused bool)`
Pause or unpause the contract.
- **Parameters**: `paused` - Boolean pause state
- **Access**: Contract owner only

#### `set-platform-fee-rate (new-rate uint)`
Update the platform fee rate (max 10%).
- **Parameters**: `new-rate` - Fee rate in basis points (e.g., 500 = 5%)
- **Access**: Contract owner only

#### `set-entry-fee-limits (min-fee uint) (max-fee uint)`
Set minimum and maximum entry fee limits.
- **Parameters**: 
  - `min-fee` - Minimum entry fee in STX
  - `max-fee` - Maximum entry fee in STX
- **Access**: Contract owner only

## Read-Only Functions

#### `get-game-info (game-id uint)`
Retrieve complete game information.
- **Returns**: Game data including players, state, prize pool, etc.

#### `get-player-position (game-id uint) (player principal)`
Get a player's current position in a game.
- **Returns**: Player position data

#### `get-player-stats (player principal)`
Retrieve player statistics.
- **Returns**: Games played, games won, total moves

#### `get-game-count`
Get the total number of games created.
- **Returns**: Current game count

## Data Structures

### Game Data
```clarity
{
  creator: principal,           // Game creator
  players: (list 4 principal), // List of players
  current-player: uint,         // Current turn (1-4)
  game-state: uint,             // 0=waiting, 1=active, 2=ended
  move-count: uint,             // Total moves made
  winner: (optional principal), // Game winner
  entry-fee: uint,              // Entry fee amount
  prize-pool: uint              // Total prize pool
}
```

### Player Position Data
```clarity
{
  position: uint,  // Current board position (0-63)
  active: bool     // Player active status
}
```

### Player Statistics
```clarity
{
  games-played: uint,  // Total games participated
  total-moves: uint,   // Total moves across all games
  games-won: uint      // Total games won
}
```

## Usage Example

### Creating and Playing a Game

1. **Create Game**
   ```clarity
   (contract-call? .strategy-game create-game u1000000) ;; 1 STX entry fee
   ```

2. **Join Game**
   ```clarity
   (contract-call? .strategy-game join-game u1)
   ```

3. **Start Game** (creator only)
   ```clarity
   (contract-call? .strategy-game start-game u1)
   ```

4. **Make Move**
   ```clarity
   (contract-call? .strategy-game make-move u1 u1) ;; Move to position 1
   ```

### Checking Game Status
```clarity
(contract-call? .strategy-game get-game-info u1)
(contract-call? .strategy-game get-player-position u1 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
```

## Configuration

### Default Settings
- Minimum entry fee: 1 STX (1,000,000 microSTX)
- Maximum entry fee: 100 STX (100,000,000 microSTX)
- Platform fee rate: 5% (500 basis points)

### Board Position Mapping
Positions are numbered 0-63 in row-major order:
```
 0  1  2  3  4  5  6  7
 8  9 10 11 12 13 14 15
16 17 18 19 20 21 22 23
24 25 26 27 28 29 30 31
32 33 34 35 36 37 38 39
40 41 42 43 44 45 46 47
48 49 50 51 52 53 54 55
56 57 58 59 60 61 62 63
```

## Security Considerations

- All moves are validated for adjacency and bounds
- Turn-based access control prevents out-of-order moves
- Entry fees are held in contract escrow until game completion
- Platform fees are automatically calculated and retained
- Contract can be paused for emergency situations