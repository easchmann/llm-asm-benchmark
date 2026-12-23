# double nrm2(long n, const double *x)
# Computes sqrt(sum_{i=0}^{n-1} x[i]^2)
# System V AMD64: n in rdi, x in rsi, result in xmm0
# Uses SSE2 (baseline for x86-64), no external calls.

    .text
    .globl nrm2
    .type  nrm2, @function
nrm2:
    # rcx = number of 4-element groups, r8 = remainder elements
    movq    %rdi, %rcx
    shr     $2, %rcx
    movq    %rdi, %r8
    and     $3, %r8

    # zero accumulators
    xorpd   %xmm0, %xmm0        # acc lane pair A
    xorpd   %xmm1, %xmm1        # acc lane pair B
    xorpd   %xmm2, %xmm2        # scalar acc (remainder)

    # main loop: 4 doubles per iteration
.Lquad_loop:
    test    %rcx, %rcx
    jz      .Lremainder
    movupd  (%rsi), %xmm4
    movupd  16(%rsi), %xmm5
    mulpd   %xmm4, %xmm4        # square both elements
    mulpd   %xmm5, %xmm5
    addpd   %xmm4, %xmm0
    addpd   %xmm5, %xmm1
    addq    $32, %rsi
    dec     %rcx
    jnz     .Lquad_loop

.Lremainder:
    test    %r8, %r8
    jz      .Lfinish
.Lrem_loop:
    movsd   (%rsi), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm2
    addq    $8, %rsi
    dec     %r8
    jnz     .Lrem_loop

.Lfinish:
    # combine the four-lane total
    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    # horizontal add: xmm0 = low + high
    movapd  %xmm0, %xmm3
    unpckhpd %xmm3, %xmm3       # %xmm3 = high lane
    addsd   %xmm3, %xmm0
    # final square root
    sqrtsd  %xmm0, %xmm0
    ret
.Lsize:
    .size nrm2, .Lsize - nrm2
