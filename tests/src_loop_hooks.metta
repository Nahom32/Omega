!(import! &self ./tests/lib/utils)
;; Omega's own load order: utilities and logging before the loop.
!(import! &self ./src/utils)
!(import! &self ./src/helper.py)
!(import! &self ../src/logger.py)
!(import! &self ./src/log)
!(initLogger)
!(import! &self ./src/loop_hooks)
!(import! &self ./src/loop)

;; The loop loads with its hook calls and the host-command branch.
!(test (get-metatype omega) Grounded)
!(test (get-metatype runHostCommands) Grounded)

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

;; Host-selected commands run through the dispatch hook with model-path reporting
;; (normalize_string renders a structured result as its Python text).
!(bind! &events (new-state ()))
!(bind! &history (new-state ()))
(= (context-event $event)
   (progn (change-state! &events (append (get-state &events) ($event))) (Event $event)))
(= (addToHistory $msg $commands $msgnew)
   (change-state! &history (append (get-state &history) (($msg $commands)))))
(= (pingDispatch $ticket $command) (Pinged $command))
!(test (configureCoreLoopDispatch hostTicket pingDispatch) True)
!(runHostCommands (Ticket 1) "msg" True ((ping 1)))
!(test (get-state &command-batch-results) ((COMMAND_RETURN (ping 1) "SUCCESS, RETURN: ['Pinged', ['ping', 1]]")))
!(test (get-state &history) (("msg" ((ping 1)))))
!(test (get-state &events) (BeforeRequest (AfterTools (Event BeforeRequest) ((ping 1)) ((COMMAND_RETURN (ping 1) "SUCCESS, RETURN: ['Pinged', ['ping', 1]]")))))

;; A command that raises is reported like a failed model tool call and recorded as
;; an error; as on the model path, only a raised error counts as a failure.
(= (failDispatch $ticket $command) (py-call (builtins.int "not a number")))
!(test (configureCoreLoopDispatch hostTicket failDispatch) True)
!(runHostCommands (Ticket 2) "msg" False ((ping 2)))
!(test (size-atom (get-state &error)) 1)
!(test (let (COMMAND_RETURN $_ $result) (car-atom (get-state &command-batch-results))
          (py-call (.find $result "ALERT_FAILED"))) 0)

;; An empty host batch with no new message runs nothing and writes no history.
!(change-state! &history ())
!(runHostCommands (Ticket 3) "msg" False ())
!(test (get-state &history) ())
!(test (get-state &command-batch-results) ())
!(test (get-state &error) ())

;; A command source that returns neither ModelCommands nor HostCommands runs nothing.
!(change-state! &command-batch-results ((COMMAND_RETURN (ping 9) "stale")))
!(rejectCommandPlan Garbage)
!(test (get-state &error) ((InvalidCommandPlan Garbage)))
!(test (get-state &command-batch-results) ())
