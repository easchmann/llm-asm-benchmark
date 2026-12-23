# double dot(long n, const double *x, const double *y)
# GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64
# AVX (128-bit VEX) only, no AVX-512, leaf function, no stack use.

    .text
    .globl dot
    .type dot, @function
dot:
    # Arguments: RDI = n (>= 1), RSI = x, RDX = y
    # Register plan:
    #   RDI/R9 : leftover element count (n mod 4), then scalar loop counter
    #   R10    : number of elements to process in the vector loop (n - n%4),
    #            used as a down-counter decrementing by 4
    #   RSI    : running pointer into x
    #   RDX    : running pointer into y
    #   XMM0   : accumulator (also the return register)
    #   XMM1/2 : loaded vectors / scratch

    # leftover = n % 4 ; remaining = n - leftover
    movq    %rdi, %r9
    andq    $3, %r9
    movq    %rdi, %r10
    subq    %r9, %r10

    # accumulator = 0
    vxorpd  %xmm0, %xmm0, %xmm0

    # ---- Phase A: scalar pre-loop over the leftover elements (0..3 of them) ----
    # Each iteration adds x[i]*y[i] into the LOW lane of XMM0.
    # XMM1 as scalar scratch: after vmulpd only its low lane matters.
    movq    %r9, %rcx
    testq   %rcx, %rcx
    jz      .Lvector

.Lscalar:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulpd  %xmm2, %xmm1, %xmm1     # xmm1 low = x[i]*y[i]
    vaddsd  %xmm1, %xmm0, %xmm0     # accumulate into low lane only
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar

.Lvector:
    # ---- Phase B: vector loop, 4 doubles per iteration ----
    # If remaining == 0 (n < 4), skip entirely; the high lane of XMM0 is
    # still 0.0 in that case (never touched anywhere), so the unconditional
    # horizontal reduction at the end stays correct.
    testq   %r10, %r10
    jz      .Lreduce

.Lvloop:
    vmovupd (%rsi), %xmm1           # x[i..i+3]   (any alignment)
    vmovupd (%rdx), %xmm2           # y[i..i+3]   (any alignment)
    vmulpd  %xmm2, %xmm1, %xmm1     # xmm1 = x * y
    vaddpd  %xmm1, %xmm0, %xmm0     # accumulate both lane sums
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %r10
    jnz     .Lvloop

.Lreduce:
    # ---- Phase C: horizontal reduction ----
    # XMM0 low lane : scalar leftover sum + lane-0 vector partial sums
    # XMM0 high lane: lane-1 vector partial sums (0.0 if the vector loop
    #                 never ran)
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 high lane = { high, high }
    vaddsd  %xmm1, %xmm0, %xmm0     # xmm0 low = low + high = total

    ret
.Lsize_dot:
    .size dot, .Lsize_dot - dot
