/*
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *
 * Computes: C_lower = beta*C_lower + alpha * A * A^T
 *
 * C is n x n (row-major), A is n x m (row-major).
 * Only lower triangle (i >= j) of C is updated.
 *
 * System V ABI:
 *   rdi = n
 *   rsi = m
 *   xmm0 = alpha (lower 64 bits)
 *   xmm1 = beta  (lower 64 bits)
 *   rdx = C
 *   rcx = A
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
    pushq   %rbp
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    /*
     * Arguments:
     *   %rdi = n
     *   %rsi = m
     *   %xmm0 = alpha
     *   %xmm1 = beta
     *   %rdx = C
     *   %rcx = A
     *
     * Save them:
     */
    movq    %rdi, %r14      /* n */
    movq    %rsi, %r15      /* m */
    movq    %rdx, %rbp      /* C */
    movq    %rcx, %r12      /* A */
    /* alpha in xmm0, beta in xmm1 */
    movapd  %xmm0, %xmm6    /* save alpha */
    movapd  %xmm1, %xmm7    /* save beta */

    /* Check if n == 0 (shouldn't happen per spec, but be safe) */
    testq   %r14, %r14
    jz      .Ldone

    /*
     * Loop over i from 0 to n-1 (outer loop).
     * For each i, compute C[i][j] for j from 0 to i.
     *
     * C[i][j] = beta * C[i][j] + alpha * sum_{k=0}^{m-1} A[i][k] * A[j][k]
     *
     * We process j in a loop. For each j, compute the dot product
     * of row i and row j of A, multiply by alpha, and add to
     * beta * C[i][j].
     *
     * To be efficient, we process j values together. Since we only
     * need j <= i, we can process multiple j's at once.
     *
     * Let's process up to 4 j values at a time using SSE.
     *
     * For a fixed i:
     *   Load A[i][k] for all k (row i of A)
     *   For each block of j values (j0, j0+1, ..., j0+3):
     *     Load A[j][k] for k=0..m-1
     *     Compute dot product
     *
     * Actually, let me think about this differently. The computation is:
     *   For i = 0 to n-1:
     *     For j = 0 to i:
     *       C[i][j] = beta * C[i][j] + alpha * dot(A[i], A[j])
     *
     * The dot product is over m elements.
     *
     * Strategy: For each i, load the entire row i of A into registers.
     * Then for each j <= i, load row j of A, compute the dot product,
     * and update C[i][j].
     *
     * Since m is runtime, we loop over k in chunks of 8 (using AVX2 with
     * 256-bit registers, or SSE2 with 128-bit). Let's use SSE2 for
     * portability, processing 2 doubles at a time, or AVX2 for 4 doubles.
     *
     * Let me use a simple approach: for each (i, j) pair, compute the dot
     * product by looping over k in steps of 8 using AVX2.
     *
     * Actually, let me restructure. For a fixed i, we need dot products
     * with rows 0, 1, ..., i. That's i+1 dot products, each of length m.
     *
     * Alternative: for a fixed i, load row i of A. Then for each j from 0
     * to i, compute dot(A[i], A[j]).
     *
     * Let me use a block approach. For each i:
     *   Load A[i][0..m-1] into memory or registers as needed.
     *   For j = 0 to i:
     *     Compute dot = sum_{k=0}^{m-1} A[i][k] * A[j][k]
     *     C[i][j] = beta * C[i][j] + alpha * dot
     *
     * Since m can be large, the innermost loop is over k.
     *
     * Let me implement the innermost k-loop using AVX2, processing 4
     * doubles at a time.
     */

    /* %r14 = n, %r15 = m, %rbp = C, %r12 = A, %xmm6 = alpha, %xmm7 = beta */

.Louter_loop:
    /* %r13 = i (current row of C and A) */
    /* i starts at 0, goes to n-1 */
    /* %r13 = i */
    /* %rbx = j, will go from 0 to i */

    movq    $0, %rbx           /* j = 0 */
    cmpq    %r13, %rbx
    jg      .Lnext_i           /* if j > i, skip */

.Linner_j_loop:
    /* Compute dot = sum_{k=0}^{m-1} A[i][k] * A[j][k] */
    /* A[i] starts at r12 + i*m*8 = r12 + r13*r15*8 */
    /* A[j] starts at r12 + j*m*8 = r12 + rbx*r15*8 */

    leaq    (%r12, %r13, 8), %r8   /* r8 = A + i*m (start of row i in A) */
    leaq    (%r12, %rbx, 8), %r9   /* r9 = A + j*m (start of row j in A) */
    /* Wait, A is n x m, row i is at offset i*m doubles = i*m*8 bytes */
    /* leaq (%r12, %r13, 8) gives r12 + r13*8, but we need r12 + r13*r15*8 */
    /* Let me fix this. */
    /* r15 = m, so row i of A is at r12 + i*m*8 = r12 + r13*r15*8 */
    /* We can't do 64-bit multiply in a lea easily. Use imul. */

    /* Let me recompute: */
    /* row_i_ptr = A + i*m*8 */
    /* row_j_ptr = A + j*m*8 */

    /* Use imul for the pointer computation */
    /* Actually, let's precompute base pointers. */
    /* A[i] = A + i*m doubles. Byte offset = i*m*8. */

    /* I'll use imulq to compute the offset. */

    movq    %r13, %r8
    imulq   %r15, %r8          /* r8 = i*m */
    leaq    (%r12, %r8, 8), %r8  /* r8 = A + i*m*8 = start of row i of A */

    movq    %rbx, %r9
    imulq   %r15, %r9          /* r9 = j*m */
    leaq    (%r12, %r9, 8), %r9  /* r9 = A + j*m*8 = start of row j of A */

    /* Now compute dot product of row i and row j of A, length m. */
    /* Use AVX2: process 4 doubles at a time. */

    /* Zero out accumulators */
    vxorpd  %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3

    movq    %r15, %r10         /* r10 = k counter, 0 to m-1 */
    movq    %r15, %r11         /* r11 = m (for comparison) */

.Ldot_loop:
    /* Check if we have at least 4 doubles left */
    cmpq    $4, %r10
    jl      .Ldot_tail

    vmovupd (%r8, %r10, 8), %ymm0   /* Load 4 doubles from A[i][k..k+3] */
    vmovupd (%r9, %r10, 8), %ymm1   /* Load 4 doubles from A[j][k..k+3] */
    vmulpd  %ymm1, %ymm0, %ymm0     /* ymm0 = A[i][k..k+3] * A[j][k..k+3] */
    vaddpd  %ymm0, %ymm4, %ymm4      /* Wait, I need to initialize ymm4... */
    /* Let me use a single accumulator ymm0 for the dot product,
       or multiple accumulators to reduce dependencies. */

    /* Actually, let me use 4 separate accumulators for the 4 lanes,
       or just one. For simplicity, use one ymm register as accumulator. */

    /* Let me redo this with proper accumulation. */
    /* I'll use ymm4 as the main accumulator. */

    /* Reset - I'll restructure */
.Ldot_loop2:
    cmpq    $4, %r10
    jl      .Ldot_tail2

    vmovupd (%r8, %r10, 8), %ymm0
    vmovupd (%r9, %r10, 8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4

    addq    $4, %r10
    jmp     .Ldot_loop2

.Ldot_tail2:
    /* Handle remaining 1-3 elements */
    cmpq    $3, %r10
    je      .Ldot_done
    cmpq    $2, %r10
    je      .Ldot_done
    cmpq    $1, %r10
    je      .Ldot_done
    /* r10 == m, nothing left */
    jmp     .Ldot_done

    /* Wait, this is getting messy. Let me restructure more carefully. */
    /* Let me start over with a cleaner approach. */

.Louter_loop2:
    movq    $0, %rbx           /* j = 0 */
    cmpq    %r13, %rbx
    jg      .Lnext_i2

.Linner_j_loop2:
    /* Compute row pointers */
    movq    %r13, %r8
    imulq   %r15, %r8
    leaq    (%r12, %r8, 8), %r8    /* r8 = &A[i][0] */
    movq    %rbx, %r9
    imulq   %r15, %r9
    leaq    (%r12, %r9, 8), %r9    /* r9 = &A[j][0] */

    /* Dot product using AVX2, 4 doubles at a time */
    vxorpd  %ymm4, %ymm4            /* accumulator = 0 */

    movq    $0, %r10                /* k = 0 */

.Lk_loop:
    cmpq    %r15, %r10
    jge     .Lk_done

    /* Load 4 doubles if possible */
    movq    %r15, %r11
    subq    %r10, %r11              /* r11 = m - k */
    cmpq    $4, %r11
    jl      .Lk_tail

    vmovupd (%r8, %r10, 8), %ymm0
    vmovupd (%r9, %r10, 8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    addq    $4, %r10
    jmp     .Lk_loop

.Lk_tail:
    /* Process remaining 1, 2, or 3 elements */
    testq   %r11, %r11
    jz      .Lk_done

    /* Load remaining as xmm (2 doubles) if >= 2, else scalar */
    cmpq    $2, %r11
    jb      .Lk_tail1

    movsd   (%r8, %r10, 8), %xmm0
    movsd   (%r9, %r10, 8), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm4
    addq    $1, %r10

    movsd   (%r8, %r10, 8), %xmm0
    movsd   (%r9, %r10, 8), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm4
    addq    $1, %r10
    jmp     .Lk_done

.Lk_tail1:
    movsd   (%r8, %r10, 8), %xmm0
    movsd   (%r9, %r10, 8), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm4
    addq    $1, %r10

.Lk_done:
    /* Now ymm4 has the dot product in its 4 lanes.
       We need to sum the 4 lanes: ymm4[0] + ymm4[1] + ymm4[2] + ymm4[3] */
    /* Move upper 128 bits to a register and add */
    vextractf128 $1, %ymm4, %ymm0
    vaddpd  %xmm0, %xmm4, %xmm4
    /* Now xmm4 has [lane0+lane2, lane1+lane3] (approximately)
       Actually: ymm4 = [a, b, c, d]
       ymm0 = [c, d]
       xmm4 = [a+c, b+d]
       Now add the two doubles in xmm4 */
    movhlps %xmm4, %xmm0
    addsd   %xmm0, %xmm4
    /* xmm4 now has the full dot product in the low double */

    /* C[i][j] = beta * C[i][j] + alpha * dot */
    /* C[i][j] is at C + i*n + j, byte offset = (i*n + j) * 8 */
    movq    %r13, %r8
    imulq   %r14, %r8              /* r8 = i*n */
    addq    %rbx, %r8              /* r8 = i*n + j */
    leaq    (%rbp, %r8, 8), %r8    /* r8 = &C[i][j] */

    movsd   (%r8), %xmm0           /* xmm0 = C[i][j] */
    mulsd   %xmm7, %xmm0           /* xmm0 = beta * C[i][j] */
    mulsd   %xmm6, %xmm4           /* xmm4 = alpha * dot */
    addsd   %xmm4, %xmm0           /* xmm0 = beta*C[i][j] + alpha*dot */
    movsd   %xmm0, (%r8)           /* C[i][j] = result */

    /* Next j */
    addq    $1, %rbx
    cmpq    %r13, %rbx
    jle     .Linner_j_loop2

.Lnext_i2:
    addq    $1, %r13
    cmpq    %r14, %r13
    jl      .Louter_loop2

.Ldone:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size syrk, .-syrk
