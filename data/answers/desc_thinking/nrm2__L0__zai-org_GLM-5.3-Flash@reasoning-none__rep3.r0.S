/*
 * double nrm2(long n, const double *x)
 *
 * Computes sqrt(x[0]^2 + x[1]^2 + ... + x[n-1]^2).
 * System V ABI: n -> %rdi, x -> %rsi, result -> %xmm0.
 *
 * Strategy: vectorized sum of squares with 4 AVX accumulators
 * (16 doubles per main-loop iteration), remainder handled in
 * chunks of 4 doubles, then a scalar tail. Final sqrt is done
 * with the sqrtsd instruction (no library call).
 */
    .text
    .p2align 4
    .globl  nrm2
    .type   nrm2, @function

nrm2:
    /* Zero accumulators. VEX-encoded xmm ops clear the full YMM. */
    vpxor   %xmm0, %xmm0, %xmm0        /* scalar accumulator for tail */
    vpxor   %xmm1, %xmm1, %xmm1        /* vector accumulator 0 */
    vpxor   %xmm2, %xmm2, %xmm2        /* vector accumulator 1 */
    vpxor   %xmm3, %xmm3, %xmm3        /* vector accumulator 2 */
    vpxor   %xmm4, %xmm4, %xmm4        /* vector accumulator 3 */

    test    %rdi, %rdi
    jle     .Lcombine                  /* n <= 0 -> return 0.0 */

    mov     %rdi, %rax
    shr     $2, %rax                   /* number of 4-double chunks */
    mov     %rdi, %rcx
    and     $3, %rcx                   /* leftover element count */

    /* Main loop: 16 doubles per iteration, 4 independent accumulators. */
.Lloop16:
    cmp     $4, %rax
    jb      .Lrem4
    vmovupd    0(%rsi),  %ymm5
    vmovupd    32(%rsi), %ymm6
    vmovupd    64(%rsi), %ymm7
    vmovupd    96(%rsi), %ymm8
    vmulpd     %ymm5, %ymm5, %ymm5
    vmulpd     %ymm6, %ymm6, %ymm6
    vmulpd     %ymm7, %ymm7, %ymm7
    vmulpd     %ymm8, %ymm8, %ymm8
    vaddpd     %ymm5, %ymm1, %ymm1
    vaddpd     %ymm6, %ymm2, %ymm2
    vaddpd     %ymm7, %ymm3, %ymm3
    vaddpd     %ymm8, %ymm4, %ymm4
    add        $128, %rsi
    sub        $4, %rax
    jmp        .Lloop16

    /* Leftover complete chunks of 4 doubles. */
.Lrem4:
    test    %rax, %rax
    jz      .Ltail
.Lloop4:
    vmovupd    (%rsi), %ymm5
    vmulpd     %ymm5, %ymm5, %ymm5
    vaddpd     %ymm5, %ymm1, %ymm1
    add        $32, %rsi
    dec        %rax
    jnz        .Lloop4

    /* Scalar tail: elements not covered by vectors (n & 3 of them). */
.Ltail:
    test    %rcx, %rcx
    jz      .Lcombine
.Lloop1:
    vmovsd     (%rsi), %xmm5
    vmulsd     %xmm5, %xmm5, %xmm5
    vaddsd     %xmm5, %xmm0, %xmm0
    add        $8, %rsi
    dec        %rcx
    jnz        .Lloop1

    /* Reduce the vertical accumulators, add tail sum, take sqrt. */
.Lcombine:
    vaddpd     %ymm2, %ymm1, %ymm1
    vaddpd     %ymm4, %ymm3, %ymm3
    vaddpd     %ymm3, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd     %xmm2, %xmm1, %xmm1        /* xmm1 = [t0, t1] */
    vhaddpd    %xmm1, %xmm1, %xmm2        /* low 64 bits = t0 + t1 */
    vaddsd     %xmm2, %xmm0, %xmm0        /* add scalar tail sum */
    vsqrtsd    %xmm0, %xmm0, %xmm0        /* result = sqrt(total) */
    vzeroupper
    ret

    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
