# double nrm2(long n, const double *x)
# System V AMD64: n in RDI, x in RSI, return in XMM0.
# AVX (256-bit) for the bulk, SSE2 scalar/packed for the tail.
    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    # ---- zero accumulators -------------------------------------------
    vpxor   %ymm1, %ymm1, %ymm1        # acc0
    vmovapd %ymm1, %ymm2               # acc1
    vmovapd %ymm1, %ymm3               # acc2
    vmovapd %ymm1, %ymm4               # acc3
    pxor    %xmm6, %xmm6               # scalar/pair accumulator

    # ---- Phase A: blocked AVX loop, 16 doubles per iteration ----------
    mov     %rdi, %rdx
    shr     $4, %rdx                   # floor(n/16) iterations
    je      .Ltail8
.Lblock16:
    vmovupd 0(%rsi),  %ymm0
    vmulpd  %ymm0, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd 32(%rsi), %ymm0
    vmulpd  %ymm0, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    vmovupd 64(%rsi), %ymm0
    vmulpd  %ymm0, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3
    vmovupd 96(%rsi), %ymm0
    vmulpd  %ymm0, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    add     $128, %rsi
    dec     %rdx
    jne     .Lblock16

    # ---- Phase B: one optional 8-double AVX block ---------------------
.Ltail8:
    mov     %rdi, %rdx
    and     $15, %rdx                  # n mod 16
    cmp     $8, %rdx
    jl      .Lpairs
    vmovupd (%rsi), %ymm0
    vmulpd  %ymm0, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    add     $32, %rsi

    # ---- Phase C: paired SSE loop, 2 doubles per iteration ------------
.Lpairs:
    mov     %rdi, %rdx
    and     $7, %rdx
    shr     $1, %rdx                   # number of remaining pairs (0..3)
    je      .Lscalar
.Lpair_loop:
    movupd  (%rsi), %xmm7
    mulpd   %xmm7, %xmm7
    addpd   %xmm7, %xmm6
    add     $16, %rsi
    dec     %rdx
    jne     .Lpair_loop

    # ---- Phase D: one optional scalar element -------------------------
.Lscalar:
    testb   $1, %dil
    je      .Lreduce
    movsd   (%rsi), %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6

    # ---- Horizontal reduction ----------------------------------------
.Lreduce:
    vmovapd %ymm1, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm5    # high half (2 doubles)
    vaddpd  %xmm5, %xmm0, %xmm0      # [d0+d2, d1+d3]
    vhaddpd %xmm0, %xmm0, %xmm0      # low double = total of all 8 lanes
    addsd   %xmm6, %xmm0             # add scalar-phase leftover
    sqrtsd  %xmm0, %xmm0             # sqrt of the sum of squares
    vzeroupper
    ret
    .size   nrm2, .-nrm2
