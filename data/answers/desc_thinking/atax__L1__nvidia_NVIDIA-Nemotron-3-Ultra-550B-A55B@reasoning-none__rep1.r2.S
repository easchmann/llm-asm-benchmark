/* atax.S  –  matrix–vector multiply + outer product (A^T A x)
 *
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * A is m×n row-major.  y[0..n-1] is the result, tmp[0..m-1] is scratch.
 * Uses AVX2 (256-bit YMM registers).  No external calls.
 */
.section .text
.balign 32
.globl atax
.type   atax,@function
atax:
    /*----------------------------------------------------------
     * System V AMD64 ABI register map on entry:
     *   RDI = m           (rows of A)
     *   RSI = n           (columns of A)
     *   RDX = A           (m × n matrix, row-major)
     *   RCX = x           (input vector, length n)
     *   R8  = y           (output vector, length n)
     *   R9  = tmp         (scratch vector, length m)
     *----------------------------------------------------------*/

    /* ---- Prologue: save non-volatile registers we will clobber ---- */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ---- Copy arguments to preserved registers ---- */
    movq    %rdi, %r12        /* r12 = m */
    movq    %rsi, %r13        /* r13 = n */
    movq    %rdx, %r14        /* r14 = A */
    movq    %rcx, %r15        /* r15 = x (base) */
    /* r8  = y (base) */
    /* r9  = tmp (base) */

    /*==========================================================
     * 1) Zero y[0..n-1]  (AVX2 32-byte stores + scalar tail)
     *==========================================================*/
    vxorpd  %ymm0, %ymm0, %ymm0          /* ymm0 = 0 */
    movq    %r13, %rcx                   /* rcx = n */
    shrq    $3, %rcx                     /* rcx = n / 4 (4 doubles per YMM) */
    testq   %rcx, %rcx
    jz      1f
    movq    %r8, %rdi                    /* rdi = y base */
.L_zero_vec:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rcx
    jnz     .L_zero_vec
1:
    movq    %r13, %rcx
    andq    $3, %rcx                     /* tail = n % 4 */
    testq   %rcx, %rcx
    jz      .L_y_done
    vzeroupper
    movq    %r8, %rdi
    rep stosq                            /* store 8-byte zeros */
.L_y_done:

    /*==========================================================
     * 2) Main loops
     *    for i = 0 .. m-1
     *        tmp[i] = dot(A[i,:], x)
     *        y += A[i,:] * tmp[i]
     *==========================================================*/
    movq    %r9, %rbp                    /* rbp = tmp base */
    movq    %r8, %r10                    /* r10 = y base (saved) */
    xorq    %r11, %r11                   /* r11 = row index i = 0 */

.L_outer:
    /* ---- 2a) tmp[i] = dot(A[i,:], x) --------------------------- */
    /* rsi = &A[i][0] */
    movq    %r11, %rax
    imulq   %r13, %rax                   /* rax = i * n */
    leaq    (%r14,%rax,8), %rsi          /* rsi = A + i*n*8 */

    /* Restore x pointer for this row */
    movq    %r15, %rdx                   /* rdx = x base */

    /* Vector dot product: two YMM accumulators, 8 doubles/iter */
    vxorpd  %ymm0, %ymm0, %ymm0          /* sum0 = 0 */
    vxorpd  %ymm1, %ymm1, %ymm1          /* sum1 = 0 */
    movq    %r13, %rcx
    shrq    $3, %rcx                     /* rcx = n / 8 */
    testq   %rcx, %rcx
    jz      .L_dot_tail
.L_dot_vec:
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm2
    vmovupd 32(%rdx), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    addq    $64, %rsi
    addq    $64, %rdx
    decq    %rcx
    jnz     .L_dot_vec

    /* Horizontal add of the two YMM accumulators */
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    jmp     .L_dot_store

.L_dot_tail:
    /* Scalar tail for remaining 0..7 elements */
    vxorpd  %xmm0, %xmm0, %xmm0          /* sum = 0 */
    movq    %r13, %rcx
    andq    $7, %rcx
    testq   %rcx, %rcx
    jz      .L_dot_store
.L_dot_scalar:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .L_dot_scalar

.L_dot_store:
    vmovsd  %xmm0, (%rbp,%r11,8)         /* tmp[i] = dot */

    /* ---- 2b) y += A[i,:] * tmp[i] ------------------------------ */
    vmovsd  (%rbp,%r11,8), %xmm0         /* load tmp[i] */
    vbroadcastsd %xmm0, %ymm0            /* broadcast to all 4 lanes */

    /* rsi still = &A[i][0] (not modified in tail) */
    movq    %r13, %rcx
    shrq    $2, %rcx                     /* rcx = n / 4 (4 doubles per YMM) */
    testq   %rcx, %rcx
    jz      .L_axpy_tail
.L_axpy_vec:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r10), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r10)

    vmovupd 32(%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd 32(%r10), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, 32(%r10)

    addq    $64, %rsi
    addq    $64, %r10
    decq    %rcx
    jnz     .L_axpy_vec

.L_axpy_tail:
    /* Scalar tail for remaining 0..3 elements */
    vzeroupper
    movq    %r13, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .L_next_row
.L_axpy_scalar:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r10), %xmm1, %xmm1
    vmovsd  %xmm1, (%r10)
    addq    $8, %rsi
    addq    $8, %r10
    decq    %rcx
    jnz     .L_axpy_scalar

.L_next_row:
    incq    %r11
    cmpq    %r12, %r11
    jne     .L_outer

    /* ---- Epilogue ---- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size atax, .-atax
