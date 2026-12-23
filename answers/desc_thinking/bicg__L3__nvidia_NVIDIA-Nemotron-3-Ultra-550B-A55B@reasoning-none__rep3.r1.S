/*
 * bicg.S - Implementation of the BiCG kernel.
 *
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 * Computes:
 *   s = A^T * r  (size m)
 *   q = A * p    (size n)
 *
 * A is n x m row-major. m, n >= 1. Arrays do not overlap.
 * Uses AVX2 (256-bit YMM registers, 4 doubles per vector).
 */

.text
.align 16
.globl bicg
.type bicg, @function

bicg:
    /* System V AMD64 ABI register mapping:
     * rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
     * [rsp+8] = r (7th argument on stack)
     * Callee-saved registers: rbx, rbp, r12-r15
     */

    /* Prologue: save callee-saved registers we will use */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load arguments into callee-saved registers for preservation across loops */
    movq    %rdi, %r15        /* m */
    movq    %rsi, %r14        /* n */
    movq    %rdx, %r13        /* A */
    movq    %rcx, %r12        /* s */
    movq    %r8,  %rbx        /* q */
    movq    %r9,  %rbp        /* p */
    movq    48(%rsp), %r10    /* r (from stack: 6 pushes * 8 = 48 bytes offset) */

    /* ------------------------------------------------------------
     * Phase 1: s = A^T * r
     * s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
     * We zero s[0..m-1] first, then accumulate.
     * ------------------------------------------------------------ */

    /* Zero s vector (m elements) */
    vxorpd  %ymm0, %ymm0, %ymm0      /* ymm0 = 0.0 */
    movq    %r15, %rcx               /* rcx = m */
    movq    %r12, %rdi               /* rdi = s (dest) */
    shrq    $2, %rcx                 /* m/4 vectors */
    jz      2f
1:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rcx
    jnz     1b
2:
    testq   $2, %r15
    jz      3f
    vmovupd %xmm0, (%rdi)
    addq    $16, %rdi
3:
    testq   $1, %r15
    jz      4f
    vmovsd  %xmm0, (%rdi)
4:

    /* Accumulate s += A^T * r */
    /* Outer loop over i = 0..n-1 */
    movq    %r14, %rcx               /* rcx = n (outer loop counter) */
    movq    %r13, %rsi               /* rsi = A base */
    movq    %r10, %rdi               /* rdi = r base */
    movq    %r12, %r8                /* r8 = s base */
    testq   %rcx, %rcx
    jz      .L_done_s

.L_outer_i:
    /* Load r[i] and broadcast to ymm1 */
    vmovsd  (%rdi), %xmm1
    vbroadcastsd %xmm1, %ymm1        /* ymm1 = {r[i], r[i], r[i], r[i]} */

    /* Inner loop over j = 0..m-1 step 4 */
    movq    %r15, %rdx               /* rdx = m */
    shrq    $2, %rdx                 /* rdx = m/4 */
    movq    %rsi, %r9                /* r9 = A row pointer */
    movq    %r8,  %r10               /* r10 = s pointer */
    testq   %rdx, %rdx
    jz      .L_s_tail

.L_s_vec_loop:
    /* Load 4 elements of A[i, j..j+3] */
    vmovupd (%r9), %ymm2
    /* Multiply by r[i] */
    vmulpd  %ymm1, %ymm2, %ymm2
    /* Load current s[j..j+3] */
    vmovupd (%r10), %ymm3
    /* Accumulate */
    vaddpd  %ymm2, %ymm3, %ymm3
    /* Store back */
    vmovupd %ymm3, (%r10)

    addq    $32, %r9
    addq    $32, %r10
    decq    %rdx
    jnz     .L_s_vec_loop

.L_s_tail:
    /* Handle remaining 1, 2, or 3 elements */
    movq    %r15, %rdx
    andq    $3, %rdx
    jz      .L_next_i

    /* We'll handle tail with scalar ops */
    movq    %r9, %r11                /* r11 = A tail pointer */
    movq    %r10, %r10               /* r10 = s tail pointer (no-op, clarifies intent) */
    vmovsd  (%rdi), %xmm1            /* reload r[i] (scalar) */

    testb   $1, %dl
    jz      1f
    vmovsd  (%r11), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r10), %xmm2, %xmm2
    vmovsd  %xmm2, (%r10)
    addq    $8, %r11
    addq    $8, %r10
1:
    testb   $2, %dl
    jz      .L_next_i
    vmovsd  (%r11), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r10), %xmm2, %xmm2
    vmovsd  %xmm2, (%r10)
    addq    $8, %r11
    addq    $8, %r10

.L_next_i:
    addq    $8, %rdi                 /* r++ */
    /* A += m * sizeof(double) = m * 8 */
    imulq   %r15, %rsi, %rsi         /* rsi = rsi + m*8? No, rsi is base. We need rsi += m*8 */
    /* Correct way: add m*8 to rsi */
    leaq    (%rsi,%r15,8), %rsi      /* rsi += m*8 */
    decq    %rcx
    jnz     .L_outer_i

.L_done_s:

    /* ------------------------------------------------------------
     * Phase 2: q = A * p
     * q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]
     * ------------------------------------------------------------ */

    /* Zero q vector (n elements) */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r14, %rcx               /* n */
    movq    %rbx, %rdi               /* q */
    shrq    $2, %rcx
    jz      2f
1:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rcx
    jnz     1b
2:
    testq   $2, %r14
    jz      3f
    vmovupd %xmm0, (%rdi)
    addq    $16, %rdi
3:
    testq   $1, %r14
    jz      4f
    vmovsd  %xmm0, (%rdi)
4:

    /* Accumulate q = A * p */
    /* Outer loop over i = 0..n-1 */
    movq    %r14, %rcx               /* n */
    movq    %r13, %rsi               /* A base */
    movq    %rbx,  %rdi              /* q base */
    movq    %rbp,  %r8               /* p base */
    testq   %rcx, %rcx
    jz      .L_done_q

.L_outer_i_q:
    /* Compute dot product of A[i,:] (length m) with p */
    vxorpd  %ymm4, %ymm4, %ymm4      /* accumulator = 0 */

    movq    %r15, %rdx               /* m */
    shrq    $2, %rdx                 /* m/4 */
    movq    %rsi, %r9                /* A row pointer */
    movq    %r8,  %r10               /* p pointer */
    testq   %rdx, %rdx
    jz      .L_q_tail

.L_q_vec_loop:
    vmovupd (%r9), %ymm2             /* A[i, j..j+3] */
    vmovupd (%r10), %ymm3            /* p[j..j+3] */
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    addq    $32, %r9
    addq    $32, %r10
    decq    %rdx
    jnz     .L_q_vec_loop

.L_q_tail:
    /* Horizontal sum of ymm4 */
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4      /* sum of 2 doubles in low 128 */
    /* Now xmm4[0] holds the vector sum */

    /* Handle tail elements (m % 4) */
    movq    %r15, %rdx
    andq    $3, %rdx
    jz      .L_store_q

    movq    %r9, %r11
    movq    %r10, %r10
    testb   $1, %dl
    jz      1f
    vmovsd  (%r11), %xmm2
    vmovsd  (%r10), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm4
    addq    $8, %r11
    addq    $8, %r10
1:
    testb   $2, %dl
    jz      .L_store_q
    vmovsd  (%r11), %xmm2
    vmovsd  (%r10), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm4
    addq    $8, %r11
    addq    $8, %r10

.L_store_q:
    vmovsd  %xmm4, (%rdi)            /* store q[i] */

    /* A += m * 8 */
    leaq    (%rsi,%r15,8), %rsi      /* rsi += m*8 */
    addq    $8, %rdi                 /* q++ */
    decq    %rcx
    jnz     .L_outer_i_q

.L_done_q:

    /* Epilogue */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size bicg, .-bicg
