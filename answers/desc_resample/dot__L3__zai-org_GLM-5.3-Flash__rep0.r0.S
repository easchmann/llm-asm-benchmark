# double dot(long n, const double *x, const double *y)
# System V AMD64: n -> %rdi, x -> %rsi, y -> %rdx, result -> %xmm0
# GNU assembler, AT&T syntax. Uses AVX (no AVX-512, no FMA dependency).

    .text
    .globl dot
    .type  dot, @function
dot:
    # Zero the four vector accumulators (also clears upper lanes).
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3

    # ---- Main loop: 16 doubles (4 x 4-lane vectors) per iteration ----
.Lloop16:
    cmp     $16, %rdi
    jb      .Lrem16

    vmovupd (%rsi), %ymm4
    vmulpd  (%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm4
    vmulpd  32(%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovupd 64(%rsi), %ymm4
    vmulpd  64(%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd 96(%rsi), %ymm4
    vmulpd  96(%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    add     $128, %rsi
    add     $128, %rdx
    sub     $16, %rdi
    jmp     .Lloop16

    # ---- Remainder: 4 doubles (one full vector) per iteration ----
.Lrem16:
    cmp     $4, %rdi
    jb      .Lscalar

    vmovupd (%rsi), %ymm4
    vmulpd  (%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rdi
    jmp     .Lrem16

    # ---- Remainder: scalar loop for the last 0-3 elements ----
.Lscalar:
    test    %rdi, %rdi
    jz      .Ldone
.Lsloop:
    movsd   (%rsi), %xmm4
    mulsd   (%rdx), %xmm4
    addsd   %xmm4, %xmm0
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Lsloop

    # ---- Horizontal sum of the four accumulators ----
.Ldone:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Reduce 256 -> 128 bits.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # Reduce 128 -> 64 bits: add high lane to low lane.
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    vzeroupper
    ret

    .size dot, .-dot
