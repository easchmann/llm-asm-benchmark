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
    movq    %rdi, %rbx        /* rbx = n (callee-saved) */
    movq    %rsi, %r12        /* r12 = x1 */
    movq    %rdx, %r13        /* r13 = x2 */
    movq    %rcx, %r14        /* r14 = y_1 */
    movq    %r8,  %r15        /* r15 = y_2 */
    movq    %r9,  %rbp        /* rbp = A (base) */

    /* Compute row stride = n * 8 bytes */
    movq    %rbx, %r10
    shlq    $3, %r10          /* r10 = row_stride */

    /* ============================================================
     * Part 1: x1 += A * y_1
     * Loop over rows i, vectorized inner product over j.
     * ============================================================ */
    xorq    %rax, %rax        /* i = 0 */

.loop_i_part1:
    /* row_ptr = A + i * row_stride */
    movq    %rax, %rdx
    imulq   %r10, %rdx
    addq    %rbp, %rdx        /* rdx = row_ptr */

    /* Clear vector accumulator (ymm0) */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* Vector loop over j (step 4) */
    movq    %rbx, %rcx
    shrq    $2, %rcx          /* rcx = n / 4 */
    testq   %rcx, %rcx
    jz      .scalar_part1
    xorq    %rsi, %rsi        /* j = 0 (reuse rsi as temp) */

.vector_j_part1:
    vmovupd (%r14,%rsi,8), %ymm1          /* load y_1[j..j+3] */
    vmovupd (%rdx,%rsi,8), %ymm2          /* load A[i][j..j+3] */
    vmulpd  %ymm2, %ymm1, %ymm1           /* y_1 * A_row */
    vaddpd  %ymm1, %ymm0, %ymm0           /* accumulate */
    addq    $4, %rsi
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
    movq    %rbx, %rsi
    andq    $-4, %rsi         /* rsi = n & ~3 */

.scalar_j_loop_part1:
    vmovsd  (%r14,%rsi,8), %xmm1
    vmovsd  (%rdx,%rsi,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rsi
    decq    %rcx
    jnz     .scalar_j_loop_part1

.store_part1:
    /* x1[i] += sum */
    vaddsd  (%r12,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%rax,8)

    /* Next row */
    incq    %rax
    cmpq    %rbx, %rax
    jl      .loop_i_part1

    /* ============================================================
     * Part 2: x2 += A^T * y_2
     * Outer loop over j, inner vectorized over i (contiguous row access).
     * ============================================================ */
    xorq    %rax, %rax        /* j = 0 */

.loop_j_part2:
    /* Broadcast y_2[j] to all lanes of ymm0 */
    vmovsd  (%r15,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* Compute row base address: A + j * stride */
    movq    %rax, %rdx
    imulq   %r10, %rdx
    addq    %rbp, %rdx        /* rdx = A + j * stride */

    /* Vector loop over i (step 4) */
    movq    %rbx, %rcx
    shrq    $2, %rcx          /* rcx = n / 4 */
    testq   %rcx, %rcx
    jz      .scalar_i_part2
    xorq    %rsi, %rsi        /* i = 0 */

.vector_i_part2:
    /* Load A[j][i..i+3] (row j, columns i..i+3) */
    vmovupd (%rdx,%rsi,8), %ymm1
    /* Load x2[i..i+3] */
    vmovupd (%r13,%rsi,8), %ymm2
    /* FMA: x2 = y_2[j] * A_row + x2 */
    vfmadd231pd %ymm0, %ymm1, %ymm2
    /* Store x2[i..i+3] */
    vmovupd %ymm2, (%r13,%rsi,8)
    addq    $4, %rsi
    decq    %rcx
    jnz     .vector_i_part2

.scalar_i_part2:
    /* Remainder loop (i from n&~3 to n-1) */
    movq    %rbx, %rcx
    andq    $3, %rcx          /* rcx = n % 4 */
    testq   %rcx, %rcx
    jz      .next_j_part2
    movq    %rbx, %rsi
    andq    $-4, %rsi         /* rsi = n & ~3 */

.scalar_i_loop_part2:
    vmovsd  (%rdx,%rsi,8), %xmm1   /* A[j][i] */
    vmovsd  (%r13,%rsi,8), %xmm2   /* x2[i] */
    vmulsd  %xmm0, %xmm1, %xmm1    /* y_2[j] * A[j][i] */
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rsi,8)
    incq    %rsi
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
