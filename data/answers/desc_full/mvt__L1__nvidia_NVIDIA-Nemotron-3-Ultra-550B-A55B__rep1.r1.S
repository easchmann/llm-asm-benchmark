/* mvt.s - Matrix-Vector Transpose multiplication
 * Computes:
 *   x1[i] += sum_j A[i][j] * y_1[j]   (matrix-vector)
 *   x2[i] += sum_j A[j][i] * y_2[j]   (transpose matrix-vector)
 * Uses AVX2 (256-bit) for double precision (4 doubles per vector).
 */

.section .text
.global mvt
.type mvt, @function
mvt:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments (System V AMD64 ABI):
     *   rdi = n
     *   rsi = x1
     *   rdx = x2
     *   rcx = y_1
     *   r8  = y_2
     *   r9  = A
     */
    movq    %rdi, %rbx        /* rbx = n */
    movq    %rsi, %r12        /* r12 = x1 */
    movq    %rcx, %r13        /* r13 = y_1 */
    movq    %r9,  %r14        /* r14 = A */
    movq    %rbx, %r15        /* r15 = n */
    shlq    $3, %r15          /* r15 = n * 8 (row stride in bytes) */

    /* ============================================================
     * Part 1: x1 += A * y_1
     * Loop over rows i, vectorized inner product over j.
     * ============================================================ */
    xorq    %rax, %rax        /* i = 0 */
    movq    %r14, %rbp        /* row_ptr = A */

.loop_i_part1:
    /* Clear vector accumulator (ymm0) */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* Vector loop over j (step 4) */
    movq    %rbx, %rcx
    shrq    $2, %rcx          /* rcx = n / 4 */
    testq   %rcx, %rcx
    jz      .scalar_part1
    xorq    %rdx, %rdx        /* j = 0 */

.vector_j_part1:
    vmovupd (%r13,%rdx,8), %ymm1          /* load y_1[j..j+3] */
    vmovupd (%rbp,%rdx,8), %ymm2          /* load A[i][j..j+3] */
    vmulpd  %ymm2, %ymm1, %ymm1           /* y_1 * A_row */
    vaddpd  %ymm1, %ymm0, %ymm0           /* accumulate */
    addq    $4, %rdx
    decq    %rcx
    jnz     .vector_j_part1

.scalar_part1:
    /* Horizontal sum of ymm0 -> xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0           /* xmm0[0] = sum of 4 elements */

    /* Remainder loop (j from n&~3 to n-1) */
    movq    %rbx, %rcx
    andq    $3, %rcx          /* rcx = n % 4 */
    testq   %rcx, %rcx
    jz      .store_part1
    movq    %rbx, %rdx
    andq    $-4, %rdx         /* rdx = n & ~3 */

.scalar_j_loop_part1:
    vmovsd  (%r13,%rdx,8), %xmm1
    vmovsd  (%rbp,%rdx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rdx
    decq    %rcx
    jnz     .scalar_j_loop_part1

.store_part1:
    /* x1[i] += sum */
    vaddsd  (%r12,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%rax,8)

    /* Next row */
    incq    %rax
    addq    %r15, %rbp        /* row_ptr += n*8 */
    cmpq    %rbx, %rax
    jl      .loop_i_part1

    /* ============================================================
     * Part 2: x2 += A^T * y_2
     * Outer loop over j, inner vectorized over i (contiguous row access).
     * ============================================================ */
    movq    %rdx, %r12        /* r12 = x2 (reuse register) */
    movq    %r8,  %r13        /* r13 = y_2 */
    movq    %r14, %rbp        /* rbp = A (base) */

    xorq    %rax, %rax        /* j = 0 */

.loop_j_part2:
    /* Broadcast y_2[j] to all lanes of ymm0 */
    vmovsd  (%r13,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* Compute row base address: A + j * stride */
    movq    %rax, %r10
    imulq   %r15, %r10        /* r10 = j * stride */
    addq    %rbp, %r10        /* r10 = A + j * stride */

    /* Vector loop over i (step 4) */
    movq    %rbx, %rcx
    shrq    $2, %rcx          /* rcx = n / 4 */
    testq   %rcx, %rcx
    jz      .scalar_i_part2
    xorq    %rdx, %rdx        /* i = 0 */

.vector_i_part2:
    /* Load A[j][i..i+3] (row j, columns i..i+3) */
    vmovupd (%r10,%rdx,8), %ymm1
    /* Load x2[i..i+3] */
    vmovupd (%r12,%rdx,8), %ymm2
    /* FMA: x2 = y_2[j] * A_row + x2 */
    vfmadd231pd %ymm0, %ymm1, %ymm2
    /* Store x2[i..i+3] */
    vmovupd %ymm2, (%r12,%rdx,8)
    addq    $4, %rdx
    decq    %rcx
    jnz     .vector_i_part2

.scalar_i_part2:
    /* Remainder loop (i from n&~3 to n-1) */
    movq    %rbx, %rcx
    andq    $3, %rcx          /* rcx = n % 4 */
    testq   %rcx, %rcx
    jz      .next_j_part2
    movq    %rbx, %rdx
    andq    $-4, %rdx         /* rdx = n & ~3 */

.scalar_i_loop_part2:
    vmovsd  (%r10,%rdx,8), %xmm1   /* A[j][i] */
    vmovsd  (%r12,%rdx,8), %xmm2   /* x2[i] */
    vmulsd  %xmm0, %xmm1, %xmm1    /* y_2[j] * A[j][i] */
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r12,%rdx,8)
    incq    %rdx
    decq    %rcx
    jnz     .scalar_i_loop_part2

.next_j_part2:
    incq    %rax
    cmpq    %rbx, %rax
    jl      .loop_j_part2

    /* Clean up AVX upper state */
    vzeroupper

    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mvt, .-mvt
