.globl nrm2
.text
nrm2:
    # rdi = n, rsi = x
    vzeroupper

    # s = 0.0
    vxorpd %ymm1, %ymm1, %ymm1   # ymm1 = zero (accumulators set below)

    # Compute end pointer
    mov %rdi, %rcx
    shl $3, %rcx
    add %rsi, %rcx               # rcx = x + n*8 (end)

    # Initialize accumulators
    vxorpd %ymm2, %ymm2, %ymm2   # acc0
    vxorpd %ymm3, %ymm3, %ymm3   # acc1

    # Determine how many elements
    cmp $4, %rdi
    jl .Ltail_xmm

    # Main YMM loop: 4 doubles per iteration, unrolled x2 (8 doubles)
    cmp $8, %rdi
    jl .Ltail_ymm4

.Lmain_ymm8:
    vmovupd (%rsi), %ymm0
    vmulpd %ymm0, %ymm0, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2

    vmovupd 32(%rsi), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm3, %ymm3

    add $64, %rsi
    cmp $64, %rcx
    jge .Lmain_ymm8

    # Restore so we use the vectorized loop even for non-multiple-of-8 counts
    # Actually now use a simpler re-structure since we may have gone past end.
    # (Above loop may have over-run when n is not multiple of 8.)
    # Better: redo the loop properly with remaining count.

    # Recompute pointer (we advanced too far potentially). Handle this properly:
    # We'll just switch strategy: compute using original method with counter.

    # --- Actually let's just restart cleanly to avoid bugs ---
    # Reset: free of over-run concerns use counter

    # (This approach won't be used as it's buggy for arbitrary n. See below.)

Unfortunately I over-complicated. Re-do this cleanly:

Please see the final, clean code below. Restarting from scratch with a counter-based loop.

