# double dot(long n, const double *x, const double *y)
# GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64
# AVX (256-bit VEX) only, no AVX-512, leaf function, no stack use.
#
# Fix vs. previous attempt: the old vector loop processed "4 doubles"
# with 128-bit XMM registers (which hold only 2 doubles) while advancing
# the pointers by 32 bytes, skipping half the data every iteration. Now
# the vector loop uses YMM registers so it really processes 4 doubles
# per 32-byte pointer advance.

    .text
    .globl dot
    .type dot, @function
dot:
    # Arguments: RDI = n (>= 1), RSI = x, RDX = y
    # Register plan:
    #   R9     : leftover element count (n mod 4)
    #   RCX    : scalar loop counter
    #   R10    : number of elements for the vector loop (n - n%4),
    #            used as a down-counter decrementing by 4
    #   RSI    : running pointer into x
    #   RDX    : running pointer into y
    #   YMM0   : accumulator (four lane sums; return value ends in XMM0)
    #   YMM1/2 : loaded vectors / scratch
    #   XMM1   : scratch for the horizontal reduction

    # leftover = n % 4 ; remaining = n - leftover
    movq    %rdi, %r9
    andq    $3, %r9
    movq    %rdi, %r10
    subq    %r9, %r10

    # accumulator (all 256 bits) = 0
    vxorpd  %xmm0, %xmm0, %xmm0

    # ---- Phase A: scalar pre-loop over the leftover elements (0..3) ----
    # Each iteration adds x[i]*y[i] into the LOW lane of XMM0.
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
    # If remaining == 0 (n < 4), skip entirely; the upper lanes of YMM0
    # are still 0.0 (the scalar loop only ever touched the low lane and
    # vxorpd zeroed everything), so the unconditional reduction at the
    # end stays correct.
    testq   %r10, %r10
    jz      .Lreduce

.Lvloop:
    vmovupd (%rsi), %ymm1           # x[i..i+3]   (any alignment)
    vmovupd (%rdx), %ymm2           # y[i..i+3]   (any alignment)
    vmulpd  %ymm2, %ymm1, %ymm1     # ymm1 = x * y  (4 products)
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate lane sums
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %r10
    jnz     .Lvloop

.Lreduce:
    # ---- Phase C: horizontal reduction ----
    # YMM0 = { s0, s1, s2, s3 } (s0 includes the scalar leftover sum,
    # s1..s3 are 0.0 when the vector loop never ran).
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = { s2, s3 }
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = { s0+s2, s1+s3 }
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 = { s1+s3, s1+s3 }
    vaddsd  %xmm1, %xmm0, %xmm0     # xmm0 low = total sum

    vzeroupper                      # clear upper YMM state for the caller
    ret
.Lsize_dot:
    .size dot, .Lsize_dot - dot
