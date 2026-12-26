/* syrk: C = alpha * A * A^T + beta * C (lower triangle only)
 * n x n C, n x m A, row-major
 *
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *
 * System V x86-64 calling convention:
 *   %rdi = n
 *   %rsi = m
 *   %xmm0 = alpha
 *   %xmm1 = beta
 *   %rdx = C
 *   %rcx = A
 */

.text
.globl syrk
.type syrk, @function

syrk:
    /* Save callee-saved registers we'll use */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /*
     * %rdi = n
     * %rsi = m
     * %xmm0 = alpha
     * %xmm1 = beta
     * %rdx = C
     * %rcx = A
     *
     * Save key values:
     * %r12 = C base
     * %r13 = A base
     * %r14 = n
     * %r15 = m
     */
    movq    %rdx, %r12      /* C base */
    movq    %rcx, %r13      /* A base */
    movq    %rdi, %r14      /* n */
    movq    %rsi, %r15      /* m */

    /*
     * We will use:
     * %rax = i
     * %r8  = j
     * %rbx = temporary
     * %r9  = pointer to A row i
     * %r11 = pointer to A row j
     * %r10 = base of C row i
     */

    /*
     * Save alpha and beta to XMM registers for later use
     */
    movsd   (%rsp), %xmm0    /* Wait, alpha is in %xmm0 already from args */
    /* Actually, let's be careful. In System V, for doubles:
       %xmm0, %xmm1, %xmm2, %xmm3 are for the first 4 double args.
       But we have:
       1. n (int/long)
       2. m (int/long)
       3. alpha (double) -> %xmm0
       4. beta (double)  -> %xmm1
       5. C (pointer)
       6. A (pointer)
     
     So alpha is in %xmm0, beta in %xmm1.
     We need to save these because we will use %xmm0-%xmm7 for computation.
    */
    /* Let's save alpha and beta to memory to be safe */
    subq    $16, %rsp
    movsd   %xmm0, 8(%rsp)    /* save alpha */
    movsd   %xmm1, 0(%rsp)    /* save beta */

    /*
     * Outer loop: i from 0 to n-1
     */
    xorq    %rax, %rax      /* i = 0 */
.Louter_loop:
    cmpq    %rax, %r14
    jge     .Ldone

    /*
     * Compute base addresses for row i of A and row i of C
     * A_row_i = A + i * m * 8
     * C_row_i = C + i * n * 8
     */
    movq    %r15, %rbx
    imulq   %rax, %rbx      /* rbx = i * m */
    salq    $3, %rbx        /* rbx = i * m * 8 */
    leaq    (%r13, %rbx), %r9   /* r9 = A_row_i */

    movq    %r14, %rbx
    imulq   %rax, %rbx      /* rbx = i * n */
    salq    $3, %rbx        /* rbx = i * n * 8 */
    leaq    (%r12, %rbx), %r10  /* r10 = C_row_i */

    /*
     * Middle loop: j from 0 to i
     * For each j, compute dot product of row i and row j of A,
     * then update C[i*n + j] = alpha * dot + beta * C[i*n + j]
     */
    xorq    %r8, %r8        /* j = 0 */
.Lmiddle_loop:
    cmpq    %rax, %r8
    jg      .Lnext_i

    /*
     * Compute dot product of A row i and A row j
     * A_row_j = A + j * m * 8
     */
    movq    %r15, %rbx
    imulq   %r8, %rbx       /* rbx = j * m */
    salq    $3, %rbx        /* rbx = j * m * 8 */
    leaq    (%r13, %rbx), %r11  /* r11 = A_row_j */

    /*
     * Vectorized dot product over k dimension
     * Use AVX with 4 doubles per vector
     * We'll accumulate in ymm0
     */
    vpxor   %ymm0, %ymm0, %ymm0    /* ymm0 = 0 (accumulator) */

    /*
     * Vectorized k loop: process 4 doubles at a time
     * ptr_i = r9, ptr_j = r11, remaining = m
     */
    movq    %r15, %rbx      /* rbx = m (remaining iterations) */

.Lk_loop:
    cmpq    $3, %rbx
    jl      .Lk_tail
    /* Load 4 doubles from A row i and 4 doubles from A row j */
    vmovupd (%r9), %ymm1    /* 4 doubles from A row i */
    vmovupd (%r11), %ymm2   /* 4 doubles from A row j */
    vmulpd  %ymm1, %ymm2, %ymm2    /* ymm2 = A_i[k..k+3] * A_j[k..k+3] */
    vaddpd  %ymm2, %ymm0, %ymm0    /* ymm0 += ymm2 */
    addq    $32, %r9
    addq    $32, %r11
    subq    $4, %rbx
    jmp     .Lk_loop

.Lk_tail:
    /* Handle remaining 1-3 elements */
    testq   %rbx, %rbx
    je      .Lk_done
    /* Scalar fallback for tail */
.Ltail_loop:
    testq   %rbx, %rbx
    je      .Lk_done
    movsd   (%r9), %xmm1
    movsd   (%r11), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm2    /* xmm2 = A_i[k] * A_j[k] */
    /* Add to lane 0 of ymm0 */
    vextractf128 $0, %ymm0, %xmm3
    vaddpd    %xmm2, %xmm3, %xmm3
    vinsertf128 $0, %xmm3, %ymm0, %ymm0
    addq      $8, %r9
    addq      $8, %r11
    subq      $1, %rbx
    jmp       .Ltail_loop

.Lk_done:
    /*
     * Now ymm0 has 4 partial sums (some may be zero if m < 4)
     * We need to do horizontal sum.
     */

    /* Horizontal sum of ymm0 */
    vextractf128 $1, %ymm0, %xmm1    /* xmm1 = [a2, a3] */
    vextractf128 $0, %ymm0, %xmm2    /* xmm2 = [a0, a1] */
    vaddpd    %xmm1, %xmm2, %xmm2           /* xmm2 = [a0+a2, a1+a3] */
    vshufpd   $0x1, %xmm2, %xmm2, %xmm2     /* xmm2 = [a1+a3, a0+a2] */
    vaddpd    %xmm2, %xmm2, %xmm2           /* xmm2 lane 0 = a0+a1+a2+a3 */

    /*
     * Compute C[i*n + j] = alpha * dot + beta * C[i*n + j]
     * C_ij is at C_row_i + j * 8 = r10 + j*8
     */
    movq    %r8, %rbx
    salq    $3, %rbx        /* rbx = j * 8 */
    leaq    (%r10, %rbx), %r11  /* r11 = &C[i*n + j] */

    /* Load current C value */
    movsd   (%r11), %xmm1   /* xmm1 = C[i*n + j] */

    /* Load alpha and beta */
    movsd   8(%rsp), %xmm3    /* alpha */
    movsd   0(%rsp), %xmm4    /* beta */

    /* Compute alpha * dot + beta * C */
    vmulpd  %xmm2, %xmm3, %xmm5    /* xmm5 = alpha * dot */
    vmulpd  %xmm1, %xmm4, %xmm6    /* xmm6 = beta * C */
    vaddpd  %xmm5, %xmm6, %xmm6    /* xmm6 = alpha * dot + beta * C */

    /* Store result */
    movsd   %xmm6, (%r11)

    /* Next j */
    incq    %r8
    jmp     .Lmiddle_loop

.Lnext_i:
    /* Next i */
    incq    %rax
    jmp     .Louter_loop

.Ldone:
    /* Restore callee-saved registers */
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size syrk, .-syrk
