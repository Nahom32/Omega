;; Loop hooks: a trusted integration may replace ingestion, preparation, the
;; prompt context, the command source and command dispatch. Every default keeps
;; plain Omega's behavior, so the loop is unchanged when nothing registers.
;; Register from trusted integration code at startup. These hooks are not a
;; security boundary by themselves: the metta skill evaluates arbitrary model
;; expressions and can reach them. An integration that must keep model output
;; away from them installs checked dispatch that excludes arbitrary evaluation.

;; Ingestion runs for new input before the Input context event. Omega already
;; ingests through that event, so the default does nothing.
;; Example: (configureCoreLoopIngest hostIngest True) passes the original text.
!(bind! &core-loop-ingest (new-state coreLoopIngestDefault))
!(bind! &core-loop-ingest-raw (new-state False))

;; Example: (coreLoopIngestDefault "hello") -> True
(= (coreLoopIngestDefault $message) True)

;; Example: (configureCoreLoopIngest hostIngest True) -> True
(= (configureCoreLoopIngest $ingest $raw)
   (progn
      (change-state! &core-loop-ingest $ingest)
      (change-state! &core-loop-ingest-raw (== $raw True))
      True))

;; Example: (configureCoreLoopIngest hostIngest) -> True, sanitized text only
(= (configureCoreLoopIngest $ingest)
   (configureCoreLoopIngest $ingest False))

;; Example: (coreLoopIngest "More detail") calls the registered ingest once.
(= (coreLoopIngest $message)
   (let $ingest (get-state &core-loop-ingest)
      (eval ($ingest $message))))

;; Example: an integration that opted in receives the original text.
(= (coreLoopIngestReceived $sanitized $original)
   (coreLoopIngest (if (get-state &core-loop-ingest-raw) $original $sanitized)))

;; Preparation runs after ingestion, before the prompt is built.
;; Example: (configureCoreLoopPrepare hostPrepare) -> True
!(bind! &core-loop-prepare (new-state coreLoopPrepareDefault))
!(bind! &core-loop-new-message (new-state False))

;; Example: (coreLoopPrepareDefault) -> True
(= (coreLoopPrepareDefault) True)

(= (configureCoreLoopPrepare $prepare)
   (progn (change-state! &core-loop-prepare $prepare) True))

;; Example: (coreLoopPrepare) calls the registered preparation once.
(= (coreLoopPrepare)
   (let $prepare (get-state &core-loop-prepare) (eval ($prepare))))

;; The prompt context; Omega's getContext by default.
;; Example: (configureCoreLoopContext hostContext) -> True
!(bind! &core-loop-context (new-state getContext))

(= (configureCoreLoopContext $context)
   (progn (change-state! &core-loop-context $context) True))

;; Example: (coreLoopContext) -> the prompt text
(= (coreLoopContext)
   (let $context (get-state &core-loop-context) (eval ($context))))

;; The command source: ModelCommands asks the model; a trusted source may return
;; (HostCommands commands), including an explicit (), to skip the model request.
;; Example: (configureCoreLoopCommandSource hostPlan) -> True
!(bind! &core-loop-command-source (new-state coreLoopModelCommandSource))

;; Example: (coreLoopModelCommandSource) -> ModelCommands
(= (coreLoopModelCommandSource) ModelCommands)

(= (configureCoreLoopCommandSource $source)
   (progn (change-state! &core-loop-command-source $source) True))

;; Example: (coreLoopCommandPlan) -> ModelCommands by default
(= (coreLoopCommandPlan)
   (let $source (get-state &core-loop-command-source) (eval ($source))))

;; Dispatch: a ticket is taken before the request, and each command runs through
;; the dispatch callback. By default commands are evaluated as Omega always did.
;; Example: (configureCoreLoopDispatch hostTicket hostDispatch) -> True
!(bind! &core-loop-dispatch-begin (new-state coreLoopDispatchBeginDefault))
!(bind! &core-loop-dispatch-command (new-state coreLoopDispatchCommandDefault))

;; Example: (coreLoopDispatchBeginDefault) -> LegacyDispatch
(= (coreLoopDispatchBeginDefault) LegacyDispatch)

;; Every result of the command, collected, exactly as Omega's loop evaluated it.
;; Example: (coreLoopDispatchCommandDefault LegacyDispatch (send "hi")) -> (<result>)
(= (coreLoopDispatchCommandDefault $ticket $command)
   (collapse (eval $command)))

(= (configureCoreLoopDispatch $begin $command)
   (progn
      (change-state! &core-loop-dispatch-begin $begin)
      (change-state! &core-loop-dispatch-command $command)
      True))

;; Example: (coreLoopDispatchBegin) -> LegacyDispatch by default
(= (coreLoopDispatchBegin)
   (let $begin (get-state &core-loop-dispatch-begin) (eval ($begin))))

;; Example: (coreLoopDispatchCommand LegacyDispatch (send "hi")) runs the command.
(= (coreLoopDispatchCommand $ticket $command)
   (let $dispatch (get-state &core-loop-dispatch-command)
      (eval ($dispatch (quote $ticket) (quote $command)))))
