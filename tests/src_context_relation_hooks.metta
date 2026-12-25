!(import! &self ./tests/lib/utils)
!(import! &self ../src/helper.py)
!(import! &self ../src/config.py)
!(import! &self ../src/utils)
!(import! &self ../src/config)
!(import! &self ../src/logger.py)
!(import! &self ../src/log)
!(import! &self ../plugins/context/frame_helpers.py)
!(import! &self ../plugins/context/contextframe)

!(test (cfv2-init-context-frames) CONTEXT-FRAMES-V2-INITIALIZED)

!(change-state! &cfv2-relational-space
    ((Relation (FrameID-1 Frame-a) (FrameID-2 Frame-b) (Class DuplicateOf) (Reason "same") (Confidence 0.9))
     (Relation (FrameID-1 Frame-a) (FrameID-2 Frame-c) (Class DependsOn) (Reason "needs") (Confidence 0.5))))

;; With no filter registered, composition keeps every relation of the frame.
!(test (size-atom (cfv2-relations-of "Frame-a")) 2)
!(test (size-atom (cfv2-get-relation "Frame-a")) 2)
!(test (size-atom (collapse (cfv2-get-relation "Frame-a"))) 1)

;; A registered filter decides what composition keeps; the raw accessor keeps all.
(= (keepDependencies (Relation $_ $_ (Class $class) $_ $_)) (== $class DependsOn))
!(change-state! &cfv2-relation-filter keepDependencies)
!(test (size-atom (cfv2-get-relation "Frame-a")) 1)
!(test (size-atom (cfv2-relations-of "Frame-a")) 2)

;; A registered init hook runs once per frame initialization.
!(bind! &init-hook-calls (new-state 0))
(= (countInit) (change-state! &init-hook-calls (+ (get-state &init-hook-calls) 1)))
!(change-state! &cfv2-init-hook countInit)
!(test (cfv2-init-context-frames) CONTEXT-FRAMES-V2-INITIALIZED)
!(test (get-state &init-hook-calls) 1)
!(test (get-state &cfv2-relational-space) ())
