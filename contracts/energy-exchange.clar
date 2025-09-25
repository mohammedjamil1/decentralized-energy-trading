;; Energy Trading Platform - Energy Exchange Contract
;; A decentralized peer-to-peer energy trading platform for renewable energy

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-input (err u103))
(define-constant err-insufficient-balance (err u104))
(define-constant err-order-not-found (err u105))
(define-constant err-order-expired (err u106))
(define-constant err-order-already-filled (err u107))
(define-constant err-invalid-price (err u108))
(define-constant err-producer-not-verified (err u109))
(define-constant err-consumer-not-registered (err u110))
(define-constant err-grid-capacity-exceeded (err u111))
(define-constant err-trading-halted (err u112))

;; Energy Source Types
(define-constant energy-type-solar u1)
(define-constant energy-type-wind u2)
(define-constant energy-type-hydro u3)
(define-constant energy-type-geothermal u4)
(define-constant energy-type-biomass u5)
(define-constant energy-type-battery u6)

;; Order Types
(define-constant order-type-market u1)
(define-constant order-type-limit u2)
(define-constant order-type-stop u3)

;; Order Status
(define-constant order-status-active u1)
(define-constant order-status-filled u2)
(define-constant order-status-cancelled u3)
(define-constant order-status-expired u4)

;; Trading parameters
(define-constant min-energy-unit u1)    ;; Minimum 1 kWh
(define-constant max-energy-unit u10000) ;; Maximum 10,000 kWh
(define-constant min-price-per-kwh u1)   ;; Minimum price in microSTX
(define-constant max-price-per-kwh u1000000) ;; Maximum price in microSTX
(define-constant trading-fee-rate u25)   ;; 0.25% trading fee (25/10000)
(define-constant fee-denominator u10000)

;; Data Variables
(define-data-var next-order-id uint u1)
(define-data-var next-trade-id uint u1)
(define-data-var next-producer-id uint u1)
(define-data-var next-consumer-id uint u1)
(define-data-var trading-active bool true)
(define-data-var total-energy-traded uint u0)
(define-data-var total-trading-volume uint u0)
(define-data-var platform-fees-collected uint u0)

;; Producer Registry
(define-map energy-producers
  { producer-id: uint }
  {
    owner: principal,
    name: (string-ascii 100),
    energy-type: uint,
    capacity-kwh: uint,
    location: (string-ascii 100),
    certification: (string-ascii 50),
    verified: bool,
    active: bool,
    total-produced: uint,
    total-sold: uint,
    carbon-credits: uint,
    registration-date: uint
  }
)

(define-map producer-by-principal
  { owner: principal }
  { producer-id: uint }
)

;; Consumer Registry
(define-map energy-consumers
  { consumer-id: uint }
  {
    owner: principal,
    name: (string-ascii 100),
    location: (string-ascii 100),
    consumption-profile: uint, ;; 1=residential, 2=commercial, 3=industrial
    verified: bool,
    active: bool,
    total-consumed: uint,
    total-purchased: uint,
    preferred-energy-types: (list 6 uint),
    registration-date: uint
  }
)

(define-map consumer-by-principal
  { owner: principal }
  { consumer-id: uint }
)

;; Energy Orders (Buy and Sell)
(define-map energy-orders
  { order-id: uint }
  {
    creator: principal,
    order-type: uint,  ;; 1=sell, 2=buy
    energy-amount: uint,  ;; in kWh
    price-per-kwh: uint,  ;; in microSTX
    energy-type: uint,
    delivery-time: uint,  ;; block height for delivery
    expiry-time: uint,    ;; order expiry
    status: uint,
    filled-amount: uint,
    created-at: uint,
    location: (string-ascii 100)
  }
)

;; Trade Executions
(define-map energy-trades
  { trade-id: uint }
  {
    seller-order-id: uint,
    buyer-order-id: uint,
    seller: principal,
    buyer: principal,
    energy-amount: uint,
    price-per-kwh: uint,
    total-value: uint,
    trading-fee: uint,
    energy-type: uint,
    trade-time: uint,
    delivery-status: uint,  ;; 1=pending, 2=delivered, 3=confirmed
    carbon-credits-generated: uint
  }
)

;; Grid Status and Capacity
(define-map grid-nodes
  { node-id: uint }
  {
    location: (string-ascii 100),
    capacity: uint,
    current-load: uint,
    frequency: uint,
    voltage: uint,
    status: uint,  ;; 1=normal, 2=warning, 3=critical
    last-updated: uint
  }
)

;; Energy Balancing
(define-map energy-balance
  { time-slot: uint }
  {
    total-supply: uint,
    total-demand: uint,
    spot-price: uint,
    grid-frequency: uint,
    timestamp: uint
  }
)

;; Carbon Credits
(define-map carbon-credits
  { credit-id: uint }
  {
    producer-id: uint,
    energy-amount: uint,
    co2-offset: uint,  ;; in grams
    verification-authority: (string-ascii 100),
    issue-date: uint,
    retired: bool,
    retirement-date: (optional uint)
  }
)

;; Trading Statistics
(define-map daily-stats
  { date: uint }
  {
    total-trades: uint,
    total-volume: uint,
    total-energy: uint,
    average-price: uint,
    peak-demand: uint,
    renewable-percentage: uint
  }
)

;; ========================================
;; PRODUCER REGISTRATION FUNCTIONS
;; ========================================

;; Register as energy producer
(define-public (register-producer
  (name (string-ascii 100))
  (energy-type uint)
  (capacity-kwh uint)
  (location (string-ascii 100))
  (certification (string-ascii 50)))
  (let ((producer-id (var-get next-producer-id)))
    (asserts! (and (>= energy-type u1) (<= energy-type u6)) err-invalid-input)
    (asserts! (> capacity-kwh u0) err-invalid-input)
    (asserts! (> (len name) u0) err-invalid-input)
    (asserts! (is-none (map-get? producer-by-principal { owner: tx-sender })) err-unauthorized)
    
    ;; Create producer record
    (map-set energy-producers
      { producer-id: producer-id }
      {
        owner: tx-sender,
        name: name,
        energy-type: energy-type,
        capacity-kwh: capacity-kwh,
        location: location,
        certification: certification,
        verified: false,
        active: true,
        total-produced: u0,
        total-sold: u0,
        carbon-credits: u0,
        registration-date: stacks-block-height
      })
    
    ;; Create principal lookup
    (map-set producer-by-principal
      { owner: tx-sender }
      { producer-id: producer-id })
    
    (var-set next-producer-id (+ producer-id u1))
    (ok producer-id)))

;; Register as energy consumer
(define-public (register-consumer
  (name (string-ascii 100))
  (location (string-ascii 100))
  (consumption-profile uint)
  (preferred-energy-types (list 6 uint)))
  (let ((consumer-id (var-get next-consumer-id)))
    (asserts! (and (>= consumption-profile u1) (<= consumption-profile u3)) err-invalid-input)
    (asserts! (> (len name) u0) err-invalid-input)
    (asserts! (is-none (map-get? consumer-by-principal { owner: tx-sender })) err-unauthorized)
    
    ;; Create consumer record
    (map-set energy-consumers
      { consumer-id: consumer-id }
      {
        owner: tx-sender,
        name: name,
        location: location,
        consumption-profile: consumption-profile,
        verified: false,
        active: true,
        total-consumed: u0,
        total-purchased: u0,
        preferred-energy-types: preferred-energy-types,
        registration-date: stacks-block-height
      })
    
    ;; Create principal lookup
    (map-set consumer-by-principal
      { owner: tx-sender }
      { consumer-id: consumer-id })
    
    (var-set next-consumer-id (+ consumer-id u1))
    (ok consumer-id)))

;; ========================================
;; ENERGY TRADING FUNCTIONS
;; ========================================

;; Create energy sell order (producers)
(define-public (create-sell-order
  (energy-amount uint)
  (price-per-kwh uint)
  (energy-type uint)
  (delivery-time uint)
  (expiry-time uint)
  (location (string-ascii 100)))
  (let (
    (order-id (var-get next-order-id))
    (producer-data (unwrap! (map-get? producer-by-principal { owner: tx-sender }) err-unauthorized))
    (producer-id (get producer-id producer-data))
    (producer (unwrap! (map-get? energy-producers { producer-id: producer-id }) err-not-found))
  )
    (asserts! (var-get trading-active) err-trading-halted)
    (asserts! (get verified producer) err-producer-not-verified)
    (asserts! (get active producer) err-producer-not-verified)
    (asserts! (and (>= energy-amount min-energy-unit) (<= energy-amount max-energy-unit)) err-invalid-input)
    (asserts! (and (>= price-per-kwh min-price-per-kwh) (<= price-per-kwh max-price-per-kwh)) err-invalid-price)
    (asserts! (> expiry-time stacks-block-height) err-invalid-input)
    (asserts! (>= delivery-time stacks-block-height) err-invalid-input)
    
    ;; Create sell order
    (map-set energy-orders
      { order-id: order-id }
      {
        creator: tx-sender,
        order-type: u1,  ;; sell order
        energy-amount: energy-amount,
        price-per-kwh: price-per-kwh,
        energy-type: energy-type,
        delivery-time: delivery-time,
        expiry-time: expiry-time,
        status: order-status-active,
        filled-amount: u0,
        created-at: stacks-block-height,
        location: location
      })
    
    (var-set next-order-id (+ order-id u1))
    (ok order-id)))

;; Create energy buy order (consumers)
(define-public (create-buy-order
  (energy-amount uint)
  (price-per-kwh uint)
  (energy-type uint)
  (delivery-time uint)
  (expiry-time uint)
  (location (string-ascii 100)))
  (let (
    (order-id (var-get next-order-id))
    (consumer-data (unwrap! (map-get? consumer-by-principal { owner: tx-sender }) err-unauthorized))
    (consumer-id (get consumer-id consumer-data))
    (consumer (unwrap! (map-get? energy-consumers { consumer-id: consumer-id }) err-not-found))
    (total-cost (* energy-amount price-per-kwh))
  )
    (asserts! (var-get trading-active) err-trading-halted)
    (asserts! (get verified consumer) err-consumer-not-registered)
    (asserts! (get active consumer) err-consumer-not-registered)
    (asserts! (and (>= energy-amount min-energy-unit) (<= energy-amount max-energy-unit)) err-invalid-input)
    (asserts! (and (>= price-per-kwh min-price-per-kwh) (<= price-per-kwh max-price-per-kwh)) err-invalid-price)
    (asserts! (> expiry-time stacks-block-height) err-invalid-input)
    (asserts! (>= delivery-time stacks-block-height) err-invalid-input)
    
    ;; Escrow payment for buy order
    (try! (stx-transfer? total-cost tx-sender (as-contract tx-sender)))
    
    ;; Create buy order
    (map-set energy-orders
      { order-id: order-id }
      {
        creator: tx-sender,
        order-type: u2,  ;; buy order
        energy-amount: energy-amount,
        price-per-kwh: price-per-kwh,
        energy-type: energy-type,
        delivery-time: delivery-time,
        expiry-time: expiry-time,
        status: order-status-active,
        filled-amount: u0,
        created-at: stacks-block-height,
        location: location
      })
    
    (var-set next-order-id (+ order-id u1))
    (ok order-id)))

;; Execute energy trade
(define-public (execute-trade (sell-order-id uint) (buy-order-id uint) (trade-amount uint))
  (let (
    (sell-order (unwrap! (map-get? energy-orders { order-id: sell-order-id }) err-order-not-found))
    (buy-order (unwrap! (map-get? energy-orders { order-id: buy-order-id }) err-order-not-found))
    (trade-id (var-get next-trade-id))
  )
    (asserts! (var-get trading-active) err-trading-halted)
    (asserts! (is-eq (get order-type sell-order) u1) err-invalid-input)  ;; must be sell order
    (asserts! (is-eq (get order-type buy-order) u2) err-invalid-input)   ;; must be buy order
    (asserts! (is-eq (get status sell-order) order-status-active) err-order-already-filled)
    (asserts! (is-eq (get status buy-order) order-status-active) err-order-already-filled)
    (asserts! (<= stacks-block-height (get expiry-time sell-order)) err-order-expired)
    (asserts! (<= stacks-block-height (get expiry-time buy-order)) err-order-expired)
    (asserts! (is-eq (get energy-type sell-order) (get energy-type buy-order)) err-invalid-input)
    (asserts! (<= (get price-per-kwh sell-order) (get price-per-kwh buy-order)) err-invalid-price)
    
    ;; Calculate trade details
    (let (
      (sell-remaining (- (get energy-amount sell-order) (get filled-amount sell-order)))
      (buy-remaining (- (get energy-amount buy-order) (get filled-amount buy-order)))
      (actual-trade-amount (if (<= trade-amount sell-remaining)
                            (if (<= trade-amount buy-remaining) trade-amount buy-remaining)
                            (if (<= sell-remaining buy-remaining) sell-remaining buy-remaining)))
      (trade-price (get price-per-kwh sell-order))  ;; Use seller's price
      (total-value (* actual-trade-amount trade-price))
      (trading-fee (/ (* total-value trading-fee-rate) fee-denominator))
      (seller-payment (- total-value trading-fee))
    )
      (asserts! (> actual-trade-amount u0) err-invalid-input)
      
      ;; Transfer payment to seller
      (try! (as-contract (stx-transfer? seller-payment tx-sender (get creator sell-order))))
      
      ;; Collect trading fee
      (var-set platform-fees-collected (+ (var-get platform-fees-collected) trading-fee))
      
      ;; Create trade record
      (map-set energy-trades
        { trade-id: trade-id }
        {
          seller-order-id: sell-order-id,
          buyer-order-id: buy-order-id,
          seller: (get creator sell-order),
          buyer: (get creator buy-order),
          energy-amount: actual-trade-amount,
          price-per-kwh: trade-price,
          total-value: total-value,
          trading-fee: trading-fee,
          energy-type: (get energy-type sell-order),
          trade-time: stacks-block-height,
          delivery-status: u1,  ;; pending delivery
          carbon-credits-generated: (/ actual-trade-amount u10)  ;; 1 credit per 10 kWh
        })
      
      ;; Update order filled amounts
      (map-set energy-orders
        { order-id: sell-order-id }
        (merge sell-order { filled-amount: (+ (get filled-amount sell-order) actual-trade-amount) }))
      
      (map-set energy-orders
        { order-id: buy-order-id }
        (merge buy-order { filled-amount: (+ (get filled-amount buy-order) actual-trade-amount) }))
      
      ;; Mark orders as filled if completely executed
      (if (is-eq (+ (get filled-amount sell-order) actual-trade-amount) (get energy-amount sell-order))
        (map-set energy-orders
          { order-id: sell-order-id }
          (merge sell-order { 
            filled-amount: (+ (get filled-amount sell-order) actual-trade-amount),
            status: order-status-filled 
          }))
        true)
      
      (if (is-eq (+ (get filled-amount buy-order) actual-trade-amount) (get energy-amount buy-order))
        (map-set energy-orders
          { order-id: buy-order-id }
          (merge buy-order { 
            filled-amount: (+ (get filled-amount buy-order) actual-trade-amount),
            status: order-status-filled 
          }))
        true)
      
      ;; Update global statistics
      (var-set total-energy-traded (+ (var-get total-energy-traded) actual-trade-amount))
      (var-set total-trading-volume (+ (var-get total-trading-volume) total-value))
      (var-set next-trade-id (+ trade-id u1))
      
      (ok trade-id))))

;; Cancel order
(define-public (cancel-order (order-id uint))
  (let ((order (unwrap! (map-get? energy-orders { order-id: order-id }) err-order-not-found)))
    (asserts! (is-eq tx-sender (get creator order)) err-unauthorized)
    (asserts! (is-eq (get status order) order-status-active) err-order-already-filled)
    
    ;; If buy order, refund escrowed funds
    (if (is-eq (get order-type order) u2)
      (let ((refund-amount (* (- (get energy-amount order) (get filled-amount order)) (get price-per-kwh order))))
        (try! (as-contract (stx-transfer? refund-amount tx-sender (get creator order)))))
      true)
    
    ;; Update order status
    (map-set energy-orders
      { order-id: order-id }
      (merge order { status: order-status-cancelled }))
    
    (ok true)))

;; ========================================
;; QUERY FUNCTIONS
;; ========================================

;; Get producer details
(define-read-only (get-producer (producer-id uint))
  (map-get? energy-producers { producer-id: producer-id }))

;; Get consumer details
(define-read-only (get-consumer (consumer-id uint))
  (map-get? energy-consumers { consumer-id: consumer-id }))

;; Get order details
(define-read-only (get-order (order-id uint))
  (map-get? energy-orders { order-id: order-id }))

;; Get trade details
(define-read-only (get-trade (trade-id uint))
  (map-get? energy-trades { trade-id: trade-id }))

;; Get producer by principal
(define-read-only (get-producer-by-principal (owner principal))
  (map-get? producer-by-principal { owner: owner }))

;; Get consumer by principal
(define-read-only (get-consumer-by-principal (owner principal))
  (map-get? consumer-by-principal { owner: owner }))

;; Get platform statistics
(define-read-only (get-platform-stats)
  (ok {
    total-energy-traded: (var-get total-energy-traded),
    total-trading-volume: (var-get total-trading-volume),
    platform-fees-collected: (var-get platform-fees-collected),
    total-producers: (- (var-get next-producer-id) u1),
    total-consumers: (- (var-get next-consumer-id) u1),
    total-orders: (- (var-get next-order-id) u1),
    total-trades: (- (var-get next-trade-id) u1),
    trading-active: (var-get trading-active)
  }))

;; Check if order is valid and active
(define-read-only (is-order-active (order-id uint))
  (match (map-get? energy-orders { order-id: order-id })
    order (and
      (is-eq (get status order) order-status-active)
      (> (get expiry-time order) stacks-block-height))
    false))

;; ========================================
;; ADMIN FUNCTIONS
;; ========================================

;; Verify producer (admin only)
(define-public (verify-producer (producer-id uint) (verified bool))
  (let ((producer (unwrap! (map-get? energy-producers { producer-id: producer-id }) err-not-found)))
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set energy-producers
      { producer-id: producer-id }
      (merge producer { verified: verified }))
    
    (ok true)))

;; Verify consumer (admin only)
(define-public (verify-consumer (consumer-id uint) (verified bool))
  (let ((consumer (unwrap! (map-get? energy-consumers { consumer-id: consumer-id }) err-not-found)))
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set energy-consumers
      { consumer-id: consumer-id }
      (merge consumer { verified: verified }))
    
    (ok true)))

;; Toggle trading (emergency pause)
(define-public (toggle-trading (active bool))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set trading-active active)
    (ok true)))

;; Withdraw platform fees (owner only)
(define-public (withdraw-platform-fees)
  (let ((fee-amount (var-get platform-fees-collected)))
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> fee-amount u0) err-insufficient-balance)
    
    (try! (as-contract (stx-transfer? fee-amount tx-sender contract-owner)))
    (var-set platform-fees-collected u0)
    
    (ok fee-amount)))

