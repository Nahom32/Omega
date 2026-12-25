!(import! &self ./tests/lib/utils)
!(import! &self ./src/loop_hooks)

;; Defaults keep plain Omega's loop behavior.
!(test (coreLoopDispatchBegin) LegacyDispatch)
!(test (coreLoopCommandPlan) ModelCommands)
!(test (coreLoopPrepare) True)
!(test (coreLoopIngestReceived "clean" "original") True)

;; The default dispatch collects every result, as the loop's (collapse (eval $s)) did.
;; Commands are quoted here because the loop passes them as data, not as calls.
(= (twoResults) (superpose (1 2)))
!(test (coreLoopDispatchCommand LegacyDispatch (quote (twoResults))) (1 2))

;; Registration replaces each hook.
(= (hostPlan) (HostCommands ((send "ready"))))
!(test (configureCoreLoopCommandSource hostPlan) True)
!(test (coreLoopCommandPlan) (HostCommands ((send "ready"))))

(= (hostIngest $message) (Ingested $message))
!(test (configureCoreLoopIngest hostIngest True) True)
!(test (coreLoopIngestReceived "clean" "original") (Ingested "original"))
!(test (configureCoreLoopIngest hostIngest) True)
!(test (coreLoopIngestReceived "clean" "original") (Ingested "clean"))

(= (hostTicket) (Ticket 1))
(= (hostDispatch $ticket $command) (Dispatched $ticket $command))
!(test (configureCoreLoopDispatch hostTicket hostDispatch) True)
!(test (coreLoopDispatchBegin) (Ticket 1))
!(test (coreLoopDispatchCommand (Ticket 1) (quote (send "ready"))) (Dispatched (Ticket 1) (send "ready")))
