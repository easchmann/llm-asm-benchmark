/*
 * gesummv: computes y = alpha * A * x + beta * B * x
 * with tmp = A * x as intermediate.
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 *   xmm0 = alpha, xmm1 = beta
 */
.section .text
.globl gesummv
.type gesummv, @function
.align 16
gesummv:
    /* rax = n & -4 (vector column limit) */
    mov     %rdi, %rax
    andq    $-4, %rax

    /* r10 = row index i = 0 */
    xor     %r10, %r10

.row_loop:
    /* Clear vector accumulators */
    vxorpd  %ymm2, %ymm2, %ymm2       # A * x accumulator
    vxorpd  %ymm3, %ymm3, %ymm3       # B * x accumulator

    /* r11 = column index j = 0 */
    xor     %r11, %r11

.vec_loop:
    cmp     %rax, %r11
    jge     .vec_done

    /* Load 4 elements of x */
    vmovupd (%r8, %r11, 8), %ymm4

    /* A row part */
    vmovupd (%rsi, %r11, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    /* B row part */
    vmovupd (%rdx, %r11, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $4, %r11
    jmp     .vec_loop

.vec_done:
    /* Reduce ymm2 (A accumulator) to scalar in xmm2 */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    /* xmm2 low 64 bits = sum_A */

    /* Reduce ymm3 (B accumulator) to scalar in xmm3 */
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    /* xmm3 low 60 bits = sum_B */

    /* Scalar loop for remaining columns (j from rax to n-1) */
.scalar_loop:
    cmp     %rdi, %r11
    jge     .scalar_done

    /* Load x[j] */
    vmovsd  (%r8, %r11, 8), %xmm4

    /* A[i][j] * x[j] */
    vmovsd  (%rsi, %r11, 8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    /* B[i][j] * x[j] */
    vmovsd  (%rdx, %r11, 8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    incq    %r11
    jmp     .scalar_loop

.scalar_done:
    /* tmp[i] = sum_A */
    vmovsd  %xmm2, (%rcx, %r10, 8)

    /* y[i] = alpha * sum_A + beta * sum_B */
    vmulsd  %xmm0, %xmm2, %xmm2       # alpha * sum_A
    vmulsd  %xmm1, %xmm3, %xmm3       # beta * sum_B
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9, %r10, 8)

    /* Advance row pointers: A += n*8, B += n*8 */
    leaq    (%rsi, %rdi, 8), %rsi
    leaq    (%rdx, %rdi, 8), %rdx

    /* Next row */
    incq    %r10
    cmp     %rdi, %r10
    jl      .row_loop

    /* Clean up upper vector state */
    vzeroupper
    ret
.size gesummv, .-gesummv
