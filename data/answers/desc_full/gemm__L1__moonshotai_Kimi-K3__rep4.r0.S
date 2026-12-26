/* void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * System V calling convention:
 *   rdi = ni, rsi = nj, rdx = nk
 *   xmm0 = alpha, xmm1 = beta
 *   rcx = C, r8 = A, r9 = B
 *
 * All matrices row-major: element (i,j) of an r x c matrix is at i*c + j.
 *
 * Vectorized over columns (j) with 256-bit AVX ops (4 doubles at a time).
 */

    .text
    .globl  gemm
    .type   gemm, @function

gemm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vbroadcastsd %xmm0, %ymm6       /* ymm6 = alpha x 4 (xmm6 = alpha scalar) */
    vbroadcastsd %xmm1, %ymm5       /* ymm5 = beta  x 4 (xmm5 = beta  scalar) */

    movq    %rsi, %r10
    shlq    $3, %r10                /* r10 = nj * 8 (row stride of B and C) */
    movq    %rdx, %r11
    shlq    $3, %r11                /* r11 = nk * 8 (row stride of A) */
    movq    %rsi, %rax
    andq    $-4, %rax
    shlq    $3, %rax                /* (nj & ~3) * 8: byte bound of vector part */
    movq    %rax, %r15              /* r15 = vector-part byte limit */

    xorl    %ebx, %ebx              /* rbx = i = 0 */
    movq    %rcx, %r12              /* r12 = &C[i][0] */
    movq    %r8,  %r13              /* r13 = &A[i][0] */

.Li_loop:
    /* ---- C[i][j] = beta * C[i][j] for all j ---- */
    xorl    %eax, %eax              /* rax = j byte offset = 0 */
.Lscale_vec:
    cmpq    %r15, %rax
    jae     .Lscale_rem
    vmovupd (%r12,%rax), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%rax)
    addq    $32, %rax
    jmp     .Lscale_vec
.Lscale_rem:
    cmpq    %r10, %rax
    jae     .Lscale_done
    vmovsd  (%r12,%rax), %xmm2
    vmulsd  %xmm5, %xmm2, %xmm2
    vmovsd  %xmm2, (%r12,%rax)
    addq    $8, %rax
    jmp     .Lscale_rem
.Lscale_done:

    /* ---- for k: C[i][j] += alpha * A[i][k] * B[k][j] ---- */
    xorl    %ebp, %ebp              /* rbp = k = 0 */
    movq    %r9, %r14               /* r14 = &B[k][0] */
.Lk_loop:
    vmovsd  (%r13,%rbp,8), %xmm2    /* A[i][k] */
    vmulsd  %xmm6, %xmm2, %xmm2     /* t = alpha * A[i][k] */
    vbroadcastsd %xmm2, %ymm3       /* ymm3 = t x 4 */

    xorl    %eax, %eax              /* rax = j byte offset = 0 */
.Lj_vec:
    cmpq    %r15, %rax
    jae     .Lj_rem
    vmovupd (%r14,%rax), %ymm0      /* B[k][j .. j+3] */
    vmulpd  %ymm3, %ymm0, %ymm0     /* t * B[k][j .. j+3] */
    vmovupd (%r12,%rax), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r12,%rax)
    addq    $32, %rax
    jmp     .Lj_vec
.Lj_rem:
    cmpq    %r10, %rax
    jae     .Lj_done
    vmovsd  (%r14,%rax), %xmm0      /* B[k][j] */
    vmulsd  %xmm2, %xmm0, %xmm0     /* t * B[k][j] */
    vmovsd  (%r12,%rax), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r12,%rax)
    addq    $8, %rax
    jmp     .Lj_rem
.Lj_done:
    incq    %rbp
    addq    %r10, %r14              /* next row of B */
    cmpq    %rdx, %rbp              /* k < nk ? */
    jb      .Lk_loop

    incq    %rbx
    addq    %r10, %r12              /* next row of C */
    addq    %r11, %r13              /* next row of A */
    cmpq    %rdi, %rbx              /* i < ni ? */
    jb      .Li_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
