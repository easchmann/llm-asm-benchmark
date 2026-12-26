/* 
 * syrk implementation for x86-64 with AVX2.
 * Computes C = beta*C + alpha*A*A^T (lower triangle only).
 * C is n x n, A is n x m, both row-major.
 */

.text
.globl syrk
.type syrk, @function
syrk:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
     *   rdi = n, rsi = m
     *   xmm0 = alpha, xmm1 = beta
     *   rdx = C, rcx = A
     */

    /* Broadcast beta to ymm0 for vector scaling */
    vbroadcastsd %xmm1, %ymm0          # beta in xmm1 -> ymm0 (all lanes)

    xorq    %rbx, %rbx                 # i = 0

.loop_i:
    cmpq    %rdi, %rbx
    jge     .end_i

    /* Compute C_row_i = C + i * n * 8 */
    movq    %rbx, %r13
    imulq   %rdi, %r13                 # i * n
    leaq    (%rdx,%r13,8), %r14        # C_row_i

    /* Compute A_row_i = A + i * m * 8 */
    movq    %rbx, %r13
    imulq   %rsi, %r13                 # i * m
    leaq    (%rcx,%r13,8), %r15        # A_row_i

    /* Scale lower triangle of C row i (elements 0..i) by beta */
    movq    %rbx, %r13
    incq    %r13                       # count = i + 1
    movq    %r14, %rax                 # pointer to current element
    movq    %r13, %r12
    shrq    $2, %r12                   # number of full vectors
    testq   %r12, %r12
    jz      .scale_scalar
.scale_vec:
    vmovupd (%rax), %ymm2              # load 4 elements
    vmulpd  %ymm0, %ymm2, %ymm2        # multiply by beta (ymm0)
    vmovupd %ymm2, (%rax)              # store back
    addq    $32, %rax
    decq    %r12
    jnz     .scale_vec
.scale_scalar:
    andq    $3, %r13
    jz      .done_scale
.scale_scalar_loop:
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2        # multiply by beta (xmm1 preserved)
    vmovsd  %xmm2, (%rax)
    addq    $8, %rax
    decq    %r13
    jnz     .scale_scalar_loop
.done_scale:

    /* Process j in blocks of 4 */
    xorq    %r12, %r12                 # j_start = 0

.loop_j_block:
    /* Check if at least 4 j's remain: j_start + 3 <= i */
    leaq    3(%r12), %rax
    cmpq    %rbx, %rax
    jg      .end_j_block

    /* Compute A row pointers for j0, j1, j2, j3 */
    movq    %r12, %rax
    imulq   %rsi, %rax
    leaq    (%rcx,%rax,8), %r8         # A_row_j0

    movq    %r12, %rax
    incq    %rax
    imulq   %rsi, %rax
    leaq    (%rcx,%rax,8), %r9         # A_row_j1

    movq    %r12, %rax
    addq    $2, %rax
    imulq   %rsi, %rax
    leaq    (%rcx,%rax,8), %r10        # A_row_j2

    movq    %r12, %rax
    addq    $3, %rax
    imulq   %rsi, %rax
    leaq    (%rcx,%rax,8), %r11        # A_row_j3

    /* Initialize vector accumulators */
    vxorpd  %ymm3, %ymm3, %ymm3        # j0
    vxorpd  %ymm4, %ymm4, %ymm4        # j1
    vxorpd  %ymm5, %ymm5, %ymm5        # j2
    vxorpd  %ymm6, %ymm6, %ymm6        # j3
    /* Initialize scalar remainder accumulators */
    vxorpd  %xmm7, %xmm7, %xmm7        # j0 rem
    vxorpd  %xmm8, %xmm8, %xmm8        # j1 rem
    vxorpd  %xmm9, %xmm9, %xmm9        # j2 rem
    vxorpd  %xmm10, %xmm10, %xmm10     # j3 rem

    /* Vectorized k-loop (process 4 doubles per iteration) */
    movq    %r15, %r13                 # A_row_i pointer
    movq    %rsi, %rbp
    shrq    $2, %rbp                   # m/4
    testq   %rbp, %rbp
    jz      .k_scalar_start
.k_vec_loop:
    vmovupd (%r13), %ymm2              # load A[i][k:k+4]

    vmovupd (%r8), %ymm11
    vmulpd  %ymm2, %ymm11, %ymm11
    vaddpd  %ymm11, %ymm3, %ymm3       # j0

    vmovupd (%r9), %ymm11
    vmulpd  %ymm2, %ymm11, %ymm11
    vaddpd  %ymm11, %ymm4, %ymm4       # j1

    vmovupd (%r10), %ymm11
    vmulpd  %ymm2, %ymm11, %ymm11
    vaddpd  %ymm11, %ymm5, %ymm5       # j2

    vmovupd (%r11), %ymm11
    vmulpd  %ymm2, %ymm11, %ymm11
    vaddpd  %ymm11, %ymm6, %ymm6       # j3

    addq    $32, %r13
    addq    $32, %r8
    addq    $32, %r9
    addq    $32, %r10
    addq    $32, %r11
    decq    %rbp
    jnz     .k_vec_loop

.k_scalar_start:
    movq    %rsi, %rax
    andq    $3, %rax                   # remainder = m % 4
    testq   %rax, %rax
    jz      .k_done
.k_scalar_loop:
    vmovsd  (%r13), %xmm2              # A[i][k]

    vmovsd  (%r8), %xmm11
    vmulsd  %xmm2, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm7, %xmm7       # j0 remainder

    vmovsd  (%r9), %xmm11
    vmulsd  %xmm2, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm8, %xmm8       # j1 remainder

    vmovsd  (%r10), %xmm11
    vmulsd  %xmm2, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm9, %xmm9       # j2 remainder

    vmovsd  (%r11), %xmm11
    vmulsd  %xmm2, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10     # j3 remainder

    addq    $8, %r13
    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r10
    addq    $8, %r11
    decq    %rax
    jnz     .k_scalar_loop

.k_done:
    /* Horizontal sum for each j: reduce 4 lanes to scalar */
    /* j0: ymm3 + xmm7 */
    vhaddpd     %ymm3, %ymm3, %ymm3    # each 128-bit lane: [s0+s1, s2+s3]
    vhaddpd     %xmm3, %xmm3, %xmm3    # xmm3: [total, total]
    vaddsd      %xmm7, %xmm3, %xmm3    # add scalar remainder

    /* j1: ymm4 + xmm8 */
    vhaddpd     %ymm4, %ymm4, %ymm4
    vhaddpd     %xmm4, %xmm4, %xmm4
    vaddsd      %xmm8, %xmm4, %xmm4

    /* j2: ymm5 + xmm9 */
    vhaddpd     %ymm5, %ymm5, %ymm5
    vhaddpd     %xmm5, %xmm5, %xmm5
    vaddsd      %xmm9, %xmm5, %xmm5

    /* j3: ymm6 + xmm10 */
    vhaddpd     %ymm6, %ymm6, %ymm6
    vhaddpd     %xmm6, %xmm6, %xmm6
    vaddsd      %xmm10, %xmm6, %xmm6

    /* Multiply by alpha */
    vmulsd  %xmm0, %xmm3, %xmm3
    vmulsd  %xmm0, %xmm4, %xmm4
    vmulsd  %xmm0, %xmm5, %xmm5
    vmulsd  %xmm0, %xmm6, %xmm6

    /* Add to C and store */
    leaq    (%r14,%r12,8), %rax        # address of C[i][j0]
    vaddsd  (%rax), %xmm3, %xmm11
    vmovsd  %xmm11, (%rax)
    vaddsd  8(%rax), %xmm4, %xmm11
    vmovsd  %xmm11, 8(%rax)
    vaddsd  16(%rax), %xmm5, %xmm11
    vmovsd  %xmm11, 16(%rax)
    vaddsd  24(%rax), %xmm6, %xmm11
    vmovsd  %xmm11, 24(%rax)

    addq    $4, %r12
    jmp     .loop_j_block

.end_j_block:
    /* Scalar loop for remaining j's (0 to 3) */
.loop_j_scalar:
    cmpq    %rbx, %r12
    jg      .end_j_scalar

    /* Compute A_row_j for this j */
    movq    %r12, %rax
    imulq   %rsi, %rax
    leaq    (%rcx,%rax,8), %r8

    /* Initialize accumulators */
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %xmm7, %xmm7, %xmm7

    /* Vectorized k-loop */
    movq    %r15, %r13
    movq    %rsi, %rbp
    shrq    $2, %rbp
    testq   %rbp, %rbp
    jz      .k_scalar_single
.k_vec_single:
    vmovupd (%r13), %ymm2
    vmovupd (%r8), %ymm11
    vmulpd  %ymm2, %ymm11, %ymm11
    vaddpd  %ymm11, %ymm3, %ymm3
    addq    $32, %r13
    addq    $32, %r8
    decq    %rbp
    jnz     .k_vec_single

.k_scalar_single:
    movq    %rsi, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .k_done_single
.k_scalar_loop_single:
    vmovsd  (%r13), %xmm2
    vmovsd  (%r8), %xmm11
    vmulsd  %xmm2, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm7, %xmm7
    addq    $8, %r13
    addq    $8, %r8
    decq    %rax
    jnz     .k_scalar_loop_single

.k_done_single:
    vhaddpd     %ymm3, %ymm3, %ymm3
    vhaddpd     %xmm3, %xmm3, %xmm3
    vaddsd      %xmm7, %xmm3, %xmm3
    vmulsd      %xmm0, %xmm3, %xmm3
    leaq        (%r14,%r12,8), %rax
    vaddsd      (%rax), %xmm3, %xmm11
    vmovsd      %xmm11, (%rax)

    incq    %r12
    jmp     .loop_j_scalar

.end_j_scalar:
    incq    %rbx
    jmp     .loop_i

.end_i:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size syrk, .-syrk
