(= (maxSessionCycles) (empty))
(= (maxNewInputLoops) (empty))
(= (maxWakeLoops) (empty))
(= (sleepInterval) (empty))
(= (provider) (empty))
(= (maxOutputToken) (empty))
(= (reasoningMode) (empty))
(= (wakeupInterval) (empty))
(= (memoryDirectory) (empty))
(= (showStartupVersion) (empty))

(= (initLoop)
   (progn (configure maxSessionCycles 0) ; zero keeps the loop unbounded
          (configure maxNewInputLoops 50) ;20
          (configure maxWakeLoops 1)
          (configure sleepInterval 1) ;10
          (configure provider Anthropic)
          (configure maxOutputToken 6000)
          (configure reasoningMode medium)
          (configure wakeupInterval 600) ;600=10 minutes
          (configure showStartupVersion True)
          (configure memoryDirectory
               (joinPath ((py-call (helper.projectRootDirectory)) memory)))
          (change-state! &prevmsg "")
          (change-state! &lastresults "")
          (change-state! &loops (maxNewInputLoops))
          (initContext)
          (messagesClear)
          ))

(= (initKnowledge)
   (progn (log INFO "loop" "Initializing knowledge base")
          (log INFO "loop" (py-call (rag.init_knowledge (embeddingprovider))))
          ()))

(= (getContext)
   (string-safe (py-str ("PROMPT: " (getPrompt (provider)) (newline)
                         (context-event Prompt) (newline)
                         "SKILLS: " (getSkillRules) (newline)
                         (getPromptExtensions) (newline)
                         "SAVE_PERMANENT_FILES_DIR: " (memoryDirectory) (newline)
                         "LAST_SKILL_USE_RESULTS: "
                            (last_chars (get-state &lastresults) (maxFeedback)) (newline)
                         "TIME: " (get_time_as_string)))))

(= (addTelegramPromptExtension)
   (if (== (commchannel) telegram)
       (let $path (joinPath ((memoryDirectory) "tg_prompt.txt"))
            (if (exists-file $path)
                (add-prompt-extension tg-prompt (read-file $path))
                (progn (log WARN "loop" (TELEGRAM_PROMPT_NOT_FOUND: $path))
                       ())))
       ()))

(= (getPromptExtensions)
   (join (newline) (collapse (prompt-extension $_))))

; dynamic prompt extension placeholder to eliminate error when no extension is added
(= (prompt-extension placeholder) (empty))

(= (HandleError $result $error)
   (case $result (
      ((Error $cmd $msg) (let $new (append (get-state &error) (($msg $cmd)))
                           (let $errorstr (swrite $result)
                             (progn
                               (change-state! &error $new)
                               (let $error (strings-concat ("ALERT_FAILED" $errorstr))
                                 True)))))
      ($else False))))

(= (collectTools)
   (py-call (providers.getTools (getSkills))))

(= (messagesGet)
   (get-state &messages_all))

(= (messagesClear)
   (change-state! &messages_all (py-call (utils.listNew))))

(= (messagesAppend $item)
   (let $episodic (get-state &messages_all)
     (change-state! &messages_all (py-call (utils.listAppend $episodic $item)))))

(= (omega)
   (omega 1))
(= (omega $k)
   (progn (if (== $k 1) (progn (initConfig)
                               (initLoop)
                               (initLogger)
                               (applySecurityPolicy)
                               (initMemory)
                               (initKnowledge)
                               (initPlugins)
                               (initChannels)
                               (addTelegramPromptExtension)
                               (if (showStartupVersion)
                                   (commChannelSend (version))
                                   ())
                               (llmProviderStart (provider)))
          (change-state! &loops (- (get-state &loops) 1)))

      (log INFO "loop" (---------iteration $k))

      (heartbeat $k)
      (let* (($received (repr (receive)))
             ($msgrcv (string-safe $received))
             ($msgnew (prog1 (and (> (string_length $msgrcv) 0) (!= $msgrcv (get-state &prevmsg)))
                             (if (> (string_length $msgrcv) 0) (change-state! &prevmsg $msgrcv) _)))
             ($msg (get-state &prevmsg))
             ($_ (if $msgnew (coreLoopIngestReceived $msg $received) _))
             ($loopSignal (context-event (Input $msg $msgnew)))
             ($_ (if (and (> $k 1) $msgnew) (change-state! &loops (maxNewInputLoops)) _))
             ($_ (change-state! &core-loop-new-message $msgnew))
             ($_ (coreLoopPrepare))
             ($prompt (coreLoopContext)))

         (if (> (get-state &loops) 0)
           (let* (($_ (change-state! &nextWakeAt (+ (get_time) (wakeupInterval))))
                  ($dispatchTicket (coreLoopDispatchBegin))
                  ($commandPlan (coreLoopCommandPlan)))
            (case $commandPlan (
             ((HostCommands $hostCommands) (runHostCommands $dispatchTicket $msg $msgnew $hostCommands))
             (ModelCommands
             (let* (($_ (log INFO "loop" $loopSignal))
                    ($system (llmRequestMessage role "system" content $prompt))
                    ($_ (messagesAppend (llmRequestMessage role "user" content $loopSignal)))
                    ($request (llmRequest $system (messagesGet) (maxOutputToken) (reasoningMode) (collectTools)))
                    ($_ (log INFO "loop" (REQUEST: (py-str ($request)))))
                    ($requestContext (context-event BeforeRequest))
                    ($response (llmProviderChat $request))
                    ($_ (log INFO "loop" (RESPONSE: (py-str ($response)))))
                    ($respstr (py-call (providers.llmResponseToSExpr $response)))
                    ($resp (catch (sread $respstr)))
                    ($_ (log INFO "loop" (RESPONSE: $resp)))
                    ($_ (change-state! &error ()))
                    ($_ (messagesClear))
                    ($_ (change-state! &command-batch-results ()))
                    ($sexpr (if (HandleError (quote $resp) $error)
                              $error
                              (progn (messagesAppend (llmToolCallMessage role "assistant"
                                                                        calls (llmResponseCalls $response)
                                                                        content "[TOOL CALL]"))
                                (collapse
                                      (let ($callid $s) (superpose $resp)
                                        (let $result
                                          (if (HandleError (quote $s) $error) $error
                                            (let $rc (catch (let $R (coreLoopDispatchCommand $dispatchTicket $s) (py-call (helper.normalize_string $R))))
                                              (if (HandleError $rc $error) $error (strings-concat ("SUCCESS, RETURN: " $rc)))))
                                          (progn
                                            ($_ (log INFO "loop" (COMMAND_RETURN: ((quote $s) $result))))
                                            (messagesAppend (llmToolCallResponseMessage role "tool" callid $callid content (last_chars $result (maxFeedback))))
                                            (change-state! &command-batch-results
                                              (append (get-state &command-batch-results) ((COMMAND_RETURN (quote $s) $result))))
                                            (quote $s)))))))))
                        (progn
                          (if (or $msgnew (not (== $sexpr ()))) (addToHistory $msg $sexpr $msgnew) _)
                          (context-event (AfterTools $requestContext $sexpr (get-state &command-batch-results)))
                          (change-state! &lastresults (string-safe (repr (get-state &command-batch-results)))))))
             ($invalid (rejectCommandPlan $invalid)))))
             (if (> (get_time) (get-state &nextWakeAt))
                 (change-state! &loops (+ 1 (maxWakeLoops)))
                 (context-event Idle))))

      (sleep (sleepInterval))
                      (cut)
                      (gc)
                      (if (and (> (maxSessionCycles) 0) (>= $k (maxSessionCycles)))
                          True
                          (omega (+ 1 $k)))))

;; One command through the dispatch callback, reported like a model tool call:
;; "SUCCESS, RETURN: ..." or the ALERT_FAILED text that HandleError records.
;; Example: (dispatchLoopCommand LegacyDispatch (quote (send "hi"))) -> "SUCCESS, RETURN: ..."
(= (dispatchLoopCommand $ticket $s)
   (if (HandleError (quote $s) $error) $error
       (let $rc (catch (let $R (coreLoopDispatchCommand $ticket $s) (py-call (helper.normalize_string $R))))
          (if (HandleError $rc $error) $error (strings-concat ("SUCCESS, RETURN: " $rc))))))

;; Runs commands a trusted command source selected, without a model request or
;; tool-call IDs. Each command goes through the dispatch callback with the ticket
;; taken before the request; errors, results, history and context events follow
;; the model path.
;; Example: (HostCommands ((send "ready"))) dispatches (send "ready") once.
(= (runHostCommands $ticket $msg $msgnew $commands)
   (let* (($_ (change-state! &error ()))
          ($_ (change-state! &command-batch-results ()))
          ($requestContext (context-event BeforeRequest))
          ($returns (collapse
             (let $s (superpose $commands)
                (COMMAND_RETURN (quote $s) (dispatchLoopCommand $ticket $s))))))
      (progn
         (change-state! &command-batch-results $returns)
         (if (or $msgnew (not (== $commands ()))) (addToHistory $msg $commands $msgnew) _)
         (context-event (AfterTools $requestContext $commands $returns))
         (change-state! &lastresults (string-safe (repr $returns))))))

;; A command source returned neither ModelCommands nor (HostCommands ...): run
;; nothing and ask no model; record the error for the next prompt.
;; Example: (rejectCommandPlan Garbage) -> the error is recorded, nothing runs, and
;; the previous batch's results are cleared.
(= (rejectCommandPlan $plan)
   (progn
      (log ERROR "loop" (InvalidCommandPlan $plan))
      (change-state! &error ((InvalidCommandPlan $plan)))
      (change-state! &command-batch-results ())
      (change-state! &lastresults (string-safe (repr (InvalidCommandPlan $plan))))))

; Legacy entry points.
(= (omegaclaw) (omega))
(= (omegaclaw $k) (omega $k))
