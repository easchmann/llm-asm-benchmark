#include <asm/asm.h>

/*
 * void gemver(long n, double alpha, double beta,
 *             double *A, const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * A is n x n row-major: A[i*n + j]
 * Updates: A = A + u1*v1^T + u2*v2^T
 *          x = x + beta*A^T*y + z
 *          w = w + alpha*A*x
 */

.globl gemver
.type gemver, @function
gemver:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load stack arguments (w, x, y, z) */
    movq    48(%rsp), %r10      /* w */
    movq    56(%rsp), %r11      /* x */
    movq    64(%rsp), %rbx      /* y */
    movq    72(%rsp), %r12      /* z */

    /* rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
     * xmm0 = alpha, xmm1 = beta
     */
    movq    %rdi, %r15
    andq    $-4, %r15           /* r15 = n & -4 (vector loop bound) */

    /* ------------------------------------------------------------
     * Step 1: A = A + u1*v1^T + u2*v2^T
     * ----------------------------------------------------------*/
    movq    %rsi, %r13          /* r13 = current row of A */
    xorq    %r14, %r14          /* row index i = 0 */

.Lrow_loop1:
    cmpq    %rdi, %r14
    jge     .Lend_row_loop1

    /* Broadcast u1[i] and u2[i] */
    vmovsd  (%rdx, %r14, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2   /* ymm2 = u1[i] */
    vmovsd  (%r8, %r14, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3   /* ymm3 = u2[i] */

    xorq    %rax, %rax          /* column index j = 0 */

.Lcol_loop1_vec:
    cmpq    %r15, %rax
    jge     .Lcol_loop1_scalar

    vmovupd (%r13, %rax, 8), %ymm6        /* A[i][j..j+3] */
    vmovupd (%rcx, %rax, 8), %ymm4        /* v1[j..j+3] */
    vmovupd (%r9, %rax, 8), %ymm5         /* v2[j..j+3] */

    vmulpd  %ymm4, %ymm2, %ymm7           /* u1[i]*v1 */
    vmulpd  %ymm5, %ymm3, %ymm4           /* u2[i]*v2 (reuse ymm4) */
    vaddpd  %ymm4, %ymm7, %ymm7           /* u1*v1 + u2*v2 */
    vaddpd  %ymm7, %ymm6, %ymm6           /* A + ... */
    vmovupd %ymm6, (%r13, %rax, 8)        /* store back */

    addq    $4, %rax
    jmp     .Lcol_loop1_vec

.Lcol_loop1_scalar:
    cmpq    %rdi, %rax
    jge     .Lend_col_loop1

    movsd   (%r13, %rax, 8), %xmm6        /* A[i][j] */
    movsd   (%rcx, %rax, 8), %xmm4        /* v1[j] */
    movsd   (%r9, %rax, 8), %xmm5         /* v2[j] */

    movapd  %xmm2, %xmm7
    mulsd   %xmm4, %xmm7                  /* u1[i]*v1[j] */
    movapd  %xmm3, %xmm4
    mulsd   %xmm5, %xmm4                  /* u2[i]*v2[j] */
    addsd   %xmm4, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, (%r13, %rax, 8)

    incq    %rax
    jmp     .Lcol_loop1_scalar

.Lend_col_loop1:
    /* Advance to next row: r13 += n*8 */
    leaq    (%r13, %rdi, 8), %r13
    incq    %r14
    jmp     .Lrow_loop1

.Lend_row_loop1:

    /* ------------------------------------------------------------
     * Step 2: x = x + beta * A^T * y
     * ----------------------------------------------------------*/
    movq    %rsi, %r13          /* reset to start of A */
    xorq    %r14, %r14          /* row index r = 0 */

.Lrow_loop2:
    cmpq    %rdi, %r14
    jge     .Lend_row_loop2

    /* t = beta * y[r] */
    vmovsd  (%rbx, %r14, 8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2         /* beta * y[r] */
    vbroadcastsd %xmm2, %ymm2           /* broadcast t */

    xorq    %rax, %rax          /* column index c = 0 */

.Lcol_loop2_vec:
    cmpq    %r15, %rax
    jge     .Lcol_loop2_scalar

    vmovupd (%r13, %rax, 8), %ymm3      /* A[r][c..c+3] */
    vmovupd (%r11, %rax, 8), %ymm4      /* x[c..c+3] */
    vmulpd  %ymm3, %ymm2, %ymm5         /* t * A[r][c..c+3] */
    vaddpd  %ymm5, %ymm4, %ymm4         /* x += ... */
    vmovupd %ymm4, (%r11, %rax, 8)      /* store back */

    addq    $4, %rax
    jmp     .Lcol_loop2_vec

.Lcol_loop2_scalar:
    cmpq    %rdi, %rax
    jge     .Lend_col_loop2

    movsd   (%r13, %rax, 8), %xmm3      /* A[r][c] */
    movsd   (%r11, %rax, 8), %xmm4      /* x[c] */
    movapd  %xmm2, %xmm5
    mulsd   %xmm3, %xmm5                /* t * A[r][c] */
    addsd   %xmm5, %xmm4
    movsd   %xmm4, (%r11, %rax, 8)

    incq    %rax
    jmp     .Lcol_loop2_scalar

.Lend_col_loop2:
    leaq    (%r13, %rdi, 8), %r13
    incq    %r14
    jmp     .Lrow_loop2

.Lend_row_loop2:

    /* ------------------------------------------------------------
     * Step 3: x = x + z
     * ----------------------------------------------------------*/
    xorq    %rax, %rax

.Lvec_add_xz:
    cmpq    %r15, %rax
    jge     .Lscalar_add_xz

    vmovupd (%r11, %rax, 8), %ymm2
    vmovupd (%r12, %rax, 8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11, %rax, 8)

    addq    $4, %rax
    jmp     .Lvec_add_xz

.Lscalar_add_xz:
    cmpq    %rdi, %rax
    jge     .Lend_add_xz

    movsd   (%r11, %rax, 8), %xmm2
    addsd   (%r12, %rax, 8), %xmm2
    movsd   %xmm2, (%r11, %rax, 8)

    incq    %rax
    jmp     .Lscalar_add_xz

.Lend_add_xz:

    /* ------------------------------------------------------------
     * Step 4: w = w + alpha * A * x
     * ----------------------------------------------------------*/
    movq    %rsi, %r13          /* reset to start of A */
    xorq    %r14, %r14          /* row index i = 0 */

.Lrow_loop4:
    cmpq    %rdi, %r14
    jge     .Lend_row_loop4

    vxorpd  %ymm2, %ymm2, %ymm2       /* vector accumulator = 0 */
    vxorpd  %xmm6, %xmm6, %xmm6       /* scalar accumulator = 0 */

    xorq    %rax, %rax          /* column index j = 0 */

.Lcol_loop4_vec:
    cmpq    %r15, %rax
    jge     .Lcol_loop4_scalar

    vmovupd (%r13, %rax, 8), %ymm3      /* A[i][j..j+3] */
    vmovupd (%r11, %rax, 8), %ymm4      /* x[j..j+3] */
    vmulpd  %ymm4, %ymm3, %ymm5         /* A[i][j]*x[j] */
    vaddpd  %ymm5, %ymm2, %ymm2         /* accumulate */

    addq    $4, %rax
    jmp     .Lcol_loop4_vec

.Lcol_loop4_scalar:
    cmpq    %rdi, %rax
    jge     .Lend_col_loop4

    movsd   (%r13, %rax, 8), %xmm3
    mulsd   (%r11, %rax, 8), %xmm3      /* A[i][j]*x[j] */
    addsd   %xmm3, %xmm6                /* scalar tail */

    incq    %rax
    jmp     .Lcol_loop4_scalar

.Lend_col_loop4:
    /* Reduce ymm2 (4 lanes) to scalar */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2         /* xmm2[0] = sum of 4 lanes */

    addsd   %xmm6, %xmm2                /* add scalar tail */
    mulsd   %xmm0, %xmm2                /* multiply by alpha */
    addsd   (%r10, %r14, 8), %xmm2      /* add w[i] */
    movsd   %xmm2, (%r10, %r14, 8)      /* store w[i] */

    leaq    (%r13, %rdi, 8), %r13
    incq    %r14
    jmp     .Lrow_loop4

.Lend_row_loop4:

    /* ------------------------------------------------------------
     * Epilogue
     * ----------------------------------------------------------*/
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

.size gemver, .-gemver
