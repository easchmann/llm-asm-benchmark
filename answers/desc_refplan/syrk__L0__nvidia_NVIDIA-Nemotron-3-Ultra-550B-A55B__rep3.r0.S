/* syrk.s - SYRK implementation using AVX
 *
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A);
 *
 * C is n x n (row-major), A is n x m (row-major).
 * Only lower triangle of C (j <= i) is updated.
 * Computes: C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k]
 */

.section .text
.globl syrk
.type syrk, @function
syrk:
    /* Save callee-saved register */
    pushq   %rbx

    /* rbx = m rounded down to multiple of 4 (vector loop bound) */
    movq    %rsi, %rbx
    andq    $-4, %rbx

    /* r9 = pointer to current row of C (starts at C, advances by 8*n each i) */
    movq    %rdx, %r9
    /* r8 = pointer to row i of A (starts at A, advances by 8*m each i) */
    movq    %rcx, %r8
    /* rdx = row index i */
    xorq    %rdx, %rdx

.loop_i:
    /* Loop over i from 0 to n-1 */
    cmpq    %rdi, %rdx
    jge     .end_i

    /* r10 = pointer to row j of A (reset to A for each i) */
    movq    %rcx, %r10
    /* r11 = column index j */
    xorq    %r11, %r11

.loop_j:
    /* Loop over j from 0 to i */
    cmpq    %rdx, %r11
    jg      .end_j

    /* Compute dot product of row i (r8) and row j (r10) */
    vxorpd  %ymm2, %ymm2, %ymm2      /* vector accumulator */
    xorq    %rax, %rax               /* k = 0 */

    /* Vectorized part: k < rbx, step 4 */
    testq   %rbx, %rbx
    jz      .after_vector
.vector_loop:
    vmovupd (%r8,%rax,8), %ymm3      /* load 4 doubles from A[i][k] */
    vmovupd (%r10,%rax,8), %ymm4     /* load 4 doubles from A[j][k] */
    vmulpd  %ymm4, %ymm3, %ymm3      /* multiply */
    vaddpd  %ymm3, %ymm2, %ymm2      /* accumulate */
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .vector_loop

.after_vector:
    /* Reduce ymm2 (4 doubles) to scalar in xmm2 */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2      /* xmm2[0] = sum of 4 lanes */

    /* Scalar tail: k from rbx to m-1 */
    cmpq    %rsi, %rax
    jge     .dot_done
.scalar_loop:
    movsd   (%r8,%rax,8), %xmm3
    mulsd   (%r10,%rax,8), %xmm3
    addsd   %xmm3, %xmm2
    incq    %rax
    cmpq    %rsi, %rax
    jl      .scalar_loop

.dot_done:
    /* xmm2 now holds the complete dot product d */
    /* Load C[i][j] */
    movsd   (%r9,%r11,8), %xmm3
    /* Scale by beta */
    mulsd   %xmm1, %xmm3
    /* Scale dot product by alpha */
    mulsd   %xmm0, %xmm2
    /* Add and store */
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r9,%r11,8)

    /* Next j */
    incq    %r11
    leaq    (%r10,%rsi,8), %r10     /* advance row j pointer by 8*m */
    jmp     .loop_j

.end_j:
    /* Next i */
    incq    %rdx
    leaq    (%r9,%rdi,8), %r9       /* advance C row pointer by 8*n */
    leaq    (%r8,%rsi,8), %r8       /* advance A row i pointer by 8*m */
    jmp     .loop_i

.end_i:
    popq    %rbx
    vzeroupper
    ret

.size syrk, .-syrk
