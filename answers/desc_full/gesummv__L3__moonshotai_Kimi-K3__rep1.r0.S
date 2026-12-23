/*
 * gesummv: y = alpha*(A*x) + beta*(B*x)
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * System V AMD64 argument registers:
 *   n = %rdi, alpha = %xmm0, beta = %xmm1,
 *   A = %rsi, B = %rdx, tmp = %rcx, x = %r8, y = %r9
 *
 * A and B are n x n row-major; rows are processed one at a time with
 * 4-wide AVX dot products against x and a scalar tail.
 */

    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    vbroadcastsd %xmm0, %ymm2       /* ymm2 = alpha, alpha, alpha, alpha */
    vbroadcastsd %xmm1, %ymm3       /* ymm3 = beta,  beta,  beta,  beta  */

    movq    %rdi, %rcx
    shlq    $3, %rcx                /* rcx = 8*n: row stride in bytes   */
                                    /* (tmp pointer not needed)         */

    movq    %rdi, %rbx
    andq    $-4, %rbx
    shlq    $3, %rbx                /* rbx = 8*(n & ~3): vec byte limit */

    movq    %rsi, %r12              /* r12 -> current row of A */
    movq    %rdx, %r13              /* r13 -> current row of B */
    xorq    %r10, %r10              /* i = 0 */

.Lrow:
    cmpq    %rdi, %r10
    jge     .Ldone

    vxorpd  %ymm4, %ymm4, %ymm4     /* accumulator: A row * x */
    vxorpd  %ymm5, %ymm5, %ymm5     /* accumulator: B row * x */
    xorq    %r11, %r11              /* byte offset for j */

.Lvec:
    cmpq    %rbx, %r11
    jge     .Lhsum

    vmovupd (%r8,%r11), %ymm7       /* x[j..j+3] */
    vmovupd (%r12,%r11), %ymm6      /* A[i][j..j+3] */
    vmulpd  %ymm7, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4

    vmovupd (%r13,%r11), %ymm8      /* B[i][j..j+3] */
    vmulpd  %ymm7, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm5, %ymm5

    addq    $32, %r11
    jmp     .Lvec

.Lhsum:
    /* reduce ymm4 and ymm5 to scalar sums in low lanes */
    vextractf128 $1, %ymm4, %xmm6
    vaddpd  %xmm6, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4     /* xmm4[0] = partial (A*x)[i] */

    vextractf128 $1, %ymm5, %xmm7
    vaddpd  %xmm7, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5     /* xmm5[0] = partial (B*x)[i] */

.Ltail:
    cmpq    %rcx, %r11
    jge     .Lfin

    vmovsd  (%r12,%r11), %xmm6
    vmulsd  (%r8,%r11), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4

    vmovsd  (%r13,%r11), %xmm7
    vmulsd  (%r8,%r11), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5

    addq    $8, %r11
    jmp     .Ltail

.Lfin:
    vmulsd  %xmm2, %xmm4, %xmm4     /* alpha * (A*x)[i] */
    vmulsd  %xmm3, %xmm5, %xmm5     /* beta  * (B*x)[i] */
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9,%r10,8)     /* y[i] = sum */

    addq    %rcx, %r12              /* advance to next row of A */
    addq    %rcx, %r13              /* advance to next row of B */
    incq    %r10
    jmp     .Lrow

.Ldone:
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
