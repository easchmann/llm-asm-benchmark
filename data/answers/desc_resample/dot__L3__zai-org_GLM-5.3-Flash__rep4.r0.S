# double dot(long n, const double *x, const double *y)
# System V AMD64: n -> rdi, x -> rsi, y -> rdx, return in xmm0
# Uses AVX (no AVX-512, no FMA3 requirement).

    .text
    .globl dot
    .type dot, @function

dot:
    # Clear vector accumulators
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

.Lloop8:
    # Process 8 doubles per iteration (2 x 4-wide vector accumulators)
    cmpq    $8, %rdi
    jb      .Ltry4
    vmovupd    (%rsi), %ymm4
    vmulpd     (%rdx), %ymm4, %ymm4
    vaddpd     %ymm4, %ymm0, %ymm0
    vmovupd  32(%rsi), %ymm4
    vmulpd   32(%rdx), %ymm4, %ymm4
    vaddpd     %ymm4, %ymm1, %ymm1
    addq    $64, %rsi
    addq    $64, %rdx
    subq    $8, %rdi
    jmp     .Lloop8

.Ltry4:
.Lloop4:
    # Process remaining 4-wide blocks
    cmpq    $4, %rdi
    jb      .Ltail
    vmovupd    (%rsi), %ymm4
    vmulpd     (%rdx), %ymm4, %ymm4
    vaddpd     %ymm4, %ymm2, %ymm2
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    jmp     .Lloop4

.Ltail:
    # Scalar tail: 0..3 remaining elements
    testq   %rdi, %rdi
    je      .Lhsum
.Ltail_loop:
    vmovsd     (%rsi), %xmm4
    vmulsd     (%rdx), %xmm4, %xmm4
    vaddsd     %xmm4, %xmm3, %xmm3
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Ltail_loop

.Lhsum:
    # Combine the vector accumulators
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # Horizontal sum: add the two 128-bit halves
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # Add the two lanes of xmm0 together
    vshufpd $1, %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Add the scalar tail accumulator into lane 0
    vaddsd  %xmm3, %xmm0, %xmm0

    vzeroupper
    ret

    .size dot, .-dot
    .section .note.GNU-stack,"",@progbits
