/* ATAX kernel: computes y = A^T * (A * x)
 *
 * void atax(long m, long n,
 *           const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * A is row-major m×n. Uses AVX2 (256-bit YMM registers, 4 doubles per vector).
 * System V AMD64 ABI:
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 */
.section .text
.balign 32
.globl atax
.type atax,@function

atax:
    /*------------------------------------------------------------
     * Prologue: save callee-saved registers we will clobber
     *----------------------------------------------------------*/
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /*------------------------------------------------------------
     * Register mapping (after prologue)
     *   rdi = m                (rows)
     *   rsi = n                (cols)
     *   rdx = A                (matrix, row-major)
     *   rcx = x                (input vector length n)
     *   r8  = y                (output vector length n)
     *   r9  = tmp              (scratch vector length m)
     *----------------------------------------------------------*/
    movq    %rdi, %r10        /* r10 = m */
    movq    %rsi, %r11        /* r11 = n */
    movq    %rdx, %r12        /* r12 = A */
    movq    %rcx, %r13        /* r13 = x */
    movq    %r8,  %r14        /* r14 = y */
    movq    %r9,  %r15        /* r15 = tmp */

    /*------------------------------------------------------------
     * Step 1: y[0..n-1] = 0
     *----------------------------------------------------------*/
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r11, %rax        /* rax = n */
    movq    %r14, %rdi        /* rdi = y */
    shrq    $2, %rax          /* rax = n/4 (vector count) */
    jz      2f                /* if n<4, skip vector loop */
1:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rax
    jnz     1b
2:
    /* scalar tail for n%4 */
    movq    %r11, %rax
    andq    $3, %rax
    jz      3f
    movq    %r14, %rdi
    vxorpd  %xmm0, %xmm0, %xmm0
3:
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rax
    jnz     3b

    /*------------------------------------------------------------
     * Main loop over rows i = 0 .. m-1
     *----------------------------------------------------------*/
    xorq    %rax, %rax        /* row index i = 0 */
    testq   %r10, %r10
    jz      .L_done_rows      /* m == 0 (should not happen per spec) */

.L_row_loop:
    /* tmp[i] = 0; compute dot(A[i,:], x) into tmp[i] */
    vxorpd  %ymm1, %ymm1, %ymm1       /* ymm1 = running sum (4 lanes) */

    /* pointers for this row */
    movq    %r12, %rdi                /* rdi = A */
    leaq    (%r12,%rax,8), %rdi       /* rdi = &A[i*n]  (will scale by n later) */
    imulq   %r11, %rax                /* rax = i*n */
    leaq    (%r12,%rax,8), %rdi       /* rdi = &A[i*n] */
    movq    %r13, %rsi                /* rsi = x */

    /* vectorised dot product: 4 doubles per iteration */
    movq    %r11, %rdx                /* rdx = n */
    shrq    $2, %rdx                  /* rdx = n/4 */
    jz      .L_dot_scalar

.L_dot_vec:
    vmovupd (%rdi), %ymm2             /* load 4 elements of A row */
    vmovupd (%rsi), %ymm3             /* load 4 elements of x */
    vmulpd  %ymm3, %ymm2, %ymm2       /* A * x */
    vaddpd  %ymm2, %ymm1, %ymm1       /* accumulate */
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rdx
    jnz     .L_dot_vec

.L_dot_scalar:
    /* horizontal add of ymm1 -> scalar in xmm1 */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1       /* xmm1[0] = sum of 4 lanes */

    /* scalar tail for n%4 */
    movq    %r11, %rdx
    andq    $3, %rdx
    jz      .L_dot_done
    vxorpd  %xmm2, %xmm2, %xmm2
.L_dot_tail:
    vmovsd  (%rdi), %xmm3
    vmovsd  (%rsi), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rdx
    jnz     .L_dot_tail
    vaddsd  %xmm2, %xmm1, %xmm1

.L_dot_done:
    /* store tmp[i] = dot product */
    vmovsd  %xmm1, (%r15,%rax,8)      /* tmp[i] = sum */

    /*----------------------------------------------------------
     * Second inner loop: y[j] += A[i,j] * tmp[i]  for all j
     *---------------------------------------------------------*/
    /* broadcast tmp[i] to all lanes of ymm2 */
    vbroadcastsd (%r15,%rax,8), %ymm2

    /* reset pointers to start of row i */
    movq    %r12, %rdi                /* rdi = A */
    leaq    (%r12,%rax,8), %rdi       /* &A[i*n] */
    movq    %r14, %rsi                /* rsi = y */

    movq    %r11, %rdx                /* rdx = n */
    shrq    $2, %rdx                  /* rdx = n/4 */
    jz      .L_axpy_scalar

.L_axpy_vec:
    vmovupd (%rdi), %ymm3             /* load A[i, j..j+3] */
    vmulpd  %ymm2, %ymm3, %ymm3       /* * tmp[i] */
    vaddpd  (%rsi), %ymm3, %ymm3      /* + y[j..j+3] */
    vmovupd %ymm3, (%rsi)             /* store back */
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rdx
    jnz     .L_axpy_vec

.L_axpy_scalar:
    movq    %r11, %rdx
    andq    $3, %rdx
    jz      .L_row_advance
.L_axpy_tail:
    vmovsd  (%rdi), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3       /* xmm2 holds tmp[i] in low lane */
    vaddsd  (%rsi), %xmm3, %xmm3
    vmovsd  %xmm3, (%rsi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rdx
    jnz     .L_axpy_tail

.L_row_advance:
    /* next row */
    incq    %rax                      /* i++ */
    cmpq    %r10, %rax                /* compare with m */
    jne     .L_row_loop

.L_done_rows:
    /*------------------------------------------------------------
     * Epilogue
     *----------------------------------------------------------*/
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size atax, .-atax
