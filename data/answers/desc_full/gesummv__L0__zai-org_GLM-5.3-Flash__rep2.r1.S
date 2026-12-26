# void gesummv(long n, double alpha, double beta, const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# SysV AMD64 arg registers:
#   n    -> %rdi      alpha -> %xmm0
#   A    -> %rsi      beta  -> %xmm1
#   B    -> %rdx      tmp   -> %rcx
#   x    -> %r8       y     -> %r9
#
# Row i: accA = sum_j A[i*n+j]*x[j], accB = sum_j B[i*n+j]*x[j]
#        tmp[i] = accA ; y[i] = alpha*accA + beta*accB
#
# Vector loop processes 8 doubles per iteration (two 4-wide AVX chunks),
# scalar tail handles the remaining 0..7 elements.

    .text
    .globl  gesummv
    .type   gesummv, @function
    .p2align 4
gesummv:
    pushq   %rbx
    pushq   %r12

    leaq    (,%rdi,8), %r11         /* r11 = 8*n : row stride in bytes */
    leaq    -63(%r11), %rbx         /* loop limit for the 8-wide vector loop */
    movq    %rdi, %r12              /* row counter */

.Lrow_loop:
    /* zero accumulators */
    vxorpd  %ymm2,  %ymm2,  %ymm2           /* A low chunk accumulator  */
    vxorpd  %ymm3,  %ymm3,  %ymm3           /* B low chunk accumulator  */
    vxorpd  %ymm9,  %ymm9,  %ymm9           /* A high chunk accumulator */
    vxorpd  %ymm10, %ymm10, %ymm10          /* B high chunk accumulator */
    vxorpd  %xmm8,  %xmm8,  %xmm8           /* scalar tail accumulator (A) */
    vxorpd  %xmm15, %xmm15, %xmm15          /* scalar tail accumulator (B) */
    xorl    %eax, %eax

    /* ---- 8 elements per iteration ---- */
.Lvec8:
    vmovupd (%r8,%rax), %ymm7               /* x[j..j+3], x[j+4..j+7] */
    vmulpd  (%rsi,%rax), %ymm7, %ymm5       /* A chunk 0 */
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  32(%rsi,%rax), %ymm7, %ymm5     /* A chunk 1 */
    vaddpd  %ymm5, %ymm9, %ymm9
    vmulpd  (%rdx,%rax), %ymm7, %ymm5       /* B chunk 0 */
    vaddpd  %ymm5, %ymm3, %ymm3
    vmulpd  32(%rdx,%rax), %ymm7, %ymm5     /* B chunk 1 */
    vaddpd  %ymm5, %ymm10, %ymm10
    addq    $64, %rax
    cmpq    %rbx, %rax
    jl      .Lvec8

    /* ---- scalar tail (0..7 elements) ---- */
.Ltail:
    cmpq    %r11, %rax
    jae     .Lhsum
    vmovsd  (%rsi,%rax), %xmm7
    vmulsd  (%r8,%rax), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm8, %xmm8
    vmovsd  (%rdx,%rax), %xmm7
    vmulsd  (%r8,%rax), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm15, %xmm15
    addq    $8, %rax
    jmp     .Ltail

    /* ---- horizontal reduction & final combine ---- */
.Lhsum:
    vaddpd  %ymm9,  %ymm2,  %ymm2           /* lane0: chunk-low sums,  lane1: chunk-high sums */
    vhaddpd %ymm2,  %ymm2,  %ymm2           /* xmm2 low = full A row sum */
    vaddpd  %ymm10, %ymm3,  %ymm3
    vhaddpd %ymm3,  %ymm3,  %ymm3           /* xmm3 low = full B row sum */

    vaddsd  %xmm8,  %xmm2,  %xmm2           /* add scalar tail (A) -> tmp[i] value */
    vaddsd  %xmm15, %xmm3,  %xmm3           /* add scalar tail (B) */

    vmovsd  %xmm2, (%rcx)                   /* tmp[i] = sumA */
    addq    $8, %rcx

    vmulsd  %xmm2, %xmm0, %xmm7             /* alpha * sumA */
    vmulsd  %xmm3, %xmm1, %xmm4             /* beta  * sumB */
    vaddsd  %xmm4, %xmm7, %xmm7
    vmovsd  %xmm7, (%r9)                    /* y[i] = alpha*sumA + beta*sumB */
    addq    $8, %r9

    addq    %r11, %rsi                      /* advance A to next row */
    addq    %r11, %rdx                      /* advance B to next row */
    subq    $1, %r12
    jne     .Lrow_loop

    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size   gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
