/* bicg.S - x86-64 AVX2 implementation of the BICG kernel.
 *
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 * A is an n x m matrix stored row-major: element (i, j) is A[i*m + j].
 * s and p have m elements; q and r have n elements. s and q are outputs.
 * m and n are at least 1.
 */
.section .text
.balign 32
.globl  bicg
.type   bicg, @function

bicg:
    /* ------------------------------------------------------------
     * Register mapping (System V AMD64 ABI):
     *   rdi = m         (columns)
     *   rsi = n         (rows)
     *   rdx = A         (const double *), row-major, size n*m
     *   rcx = s         (double *)      output, length m
     *   r8  = q         (double *)      output, length n
     *   r9  = p         (const double *)length m
     *   [rsp+8] = r     (const double *)length n (6th arg on stack)
     * ------------------------------------------------------------ */

    /* Save callee-saved registers we will use */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load arguments into convenient registers */
    movq    %rdi, %r12        /* r12 = m (columns) */
    movq    %rsi, %r13        /* r13 = n (rows)    */
    movq    %rdx, %r14        /* r14 = A           */
    movq    %rcx, %r15        /* r15 = s (base)    */
    movq    %r8,  %rbx        /* rbx  = q           */
    movq    %r9,  %rbp        /* rbp  = p           */
    movq    56(%rsp), %rdi    /* rdi  = r  (6th arg on stack: 6 pushes * 8 = 48, +8 return addr = 56) */

    /* ------------------------------------------------------------
     * 1. Zero vector s (length m)
     * ------------------------------------------------------------ */
    vxorpd  %ymm0, %ymm0, %ymm0          /* ymm0 = 0.0 */
    movq    %r12, %rcx                   /* rcx = m */
    shrq    $3, %rcx                     /* rcx = m / 4 (AVX2 256-bit = 4 doubles) */
    testq   %rcx, %rcx
    jz      2f
    movq    %r15, %rsi                   /* rsi = s (running pointer) */
1:
    vmovupd %ymm0, (%rsi)
    addq    $32, %rsi
    decq    %rcx
    jnz     1b
2:
    /* Remainder elements (m % 4) */
    movq    %r12, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      3f
    movq    %r15, %rsi                   /* rsi = s base */
    addq    %r12, %rsi                   /* rsi = s + m (end) */
    subq    %rcx, %rsi                   /* rsi = s + m - (m%4) (start of remainder) */
3:
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jnz     3b

    /* ------------------------------------------------------------
     * 2. Main loops over rows i = 0 .. n-1
     * ------------------------------------------------------------ */
    xorq    %rax, %rax                /* row index i = 0 */

.row_loop:
    cmpq    %r13, %rax
    jge     .done_rows

    /* Addresses for current row i */
    /* A_row = A + i * m */
    imulq   %r12, %rax, %rcx          /* rcx = i * m */
    leaq    (%r14,%rcx,8), %rsi       /* rsi = &A[i][0] */
    /* q[i] address */
    leaq    (%rbx,%rax,8), %rdx       /* rdx = &q[i] */
    /* r[i] scalar */
    vmovsd  (%rdi,%rax,8), %xmm5      /* xmm5 = r[i] */
    vbroadcastsd %xmm5, %ymm5         /* ymm5 = [r[i], r[i], r[i], r[i]] */

    /* --------------------------------------------------------
     * Inner loop over columns j, vectorized by 4 (AVX2)
     * -------------------------------------------------------- */
    xorq    %rcx, %rcx                /* j = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0       /* ymm0 = accumulator for q[i] */
    movq    %r12, %r8
    shrq    $2, %r8                   /* r8 = m / 4 (vector iteration count) */
    testq   %r8, %r8
    jz      .inner_done_vec

.inner_vec_loop:
    /* Load 4 elements of p[j..j+3] */
    vmovupd (%rbp,%rcx,8), %ymm1      /* ymm1 = p[j:j+3] */
    /* Load 4 elements of A[i][j..j+3] */
    vmovupd (%rsi,%rcx,8), %ymm2      /* ymm2 = A[i][j:j+3] */

    /* q[i] += sum(A[i][j] * p[j]) */
    vmulpd  %ymm1, %ymm2, %ymm3       /* ymm3 = A * p */
    vaddpd  %ymm3, %ymm0, %ymm0       /* accumulate q[i] */

    /* s[j:j+3] += r[i] * A[i][j:j+3] */
    vmulpd  %ymm5, %ymm2, %ymm3       /* ymm3 = r[i] * A */
    vmovupd (%r15,%rcx,8), %ymm6      /* ymm6 = s[j:j+3] (load) */
    vaddpd  %ymm3, %ymm6, %ymm6       /* ymm6 += r[i] * A */
    vmovupd %ymm6, (%r15,%rcx,8)      /* store back to s */

    addq    $4, %rcx
    decq    %r8
    jnz     .inner_vec_loop

.inner_done_vec:
    /* Horizontal sum of ymm0 -> q[i] */
    vhaddpd %ymm0, %ymm0, %ymm0       /* ymm0 = [a0+a1, a2+a3, a0+a1, a2+a3] */
    vextractf128 $1, %ymm0, %xmm1     /* xmm1 = upper 128 bits (a0+a1, a2+a3) */
    vaddsd  %xmm1, %xmm0, %xmm0       /* xmm0 = sum of 4 elements */
    vmovsd  %xmm0, (%rdx)             /* store q[i] */

    /* Remainder loop for (m % 4) columns */
    movq    %r12, %rcx
    andq    $3, %rcx                  /* rcx = m % 4 */
    testq   %rcx, %rcx
    jz      .next_row

    movq    %r12, %r8
    andq    $~3, %r8                  /* r8 = m - (m%4) = aligned portion length */
    xorq    %r9, %r9                  /* remainder index */
.rem_loop:
    cmpq    %rcx, %r9
    jge     .next_row

    /* Load A[i][m_aligned + r9] */
    vmovsd  (%rsi,%r8,8), %xmm1       /* A[i][j] */
    vmovsd  (%rbp,%r8,8), %xmm2       /* p[j] */
    vmulsd  %xmm2, %xmm1, %xmm3       /* A * p */
    vaddsd  %xmm3, %xmm0, %xmm0       /* accumulate q[i] (xmm0 holds scalar sum) */

    /* s[j] += r[i] * A[i][j] */
    vmovsd  (%r15,%r8,8), %xmm4       /* s[j] */
    vmulsd  %xmm5, %xmm1, %xmm3       /* r[i] * A[i][j] */
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r15,%r8,8)

    incq    %r8
    incq    %r9
    jmp     .rem_loop

.next_row:
    incq    %rax
    jmp     .row_loop

.done_rows:
    /* ------------------------------------------------------------
     * Restore callee-saved registers and return
     * ------------------------------------------------------------ */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size   bicg, .-bicg
