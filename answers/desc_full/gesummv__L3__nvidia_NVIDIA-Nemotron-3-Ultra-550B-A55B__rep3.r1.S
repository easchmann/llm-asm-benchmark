/*
 * gesummv: y = alpha * A * x + beta * B * x
 * 
 * Arguments (System V AMD64 ABI):
 *   rdi = n (long)
 *   xmm0 = alpha (double)
 *   xmm1 = beta (double)
 *   rsi = A (const double*)
 *   rdx = B (const double*)
 *   rcx = tmp (double*)
 *   r8  = x (const double*)
 *   r9  = y (double*)
 * 
 * Uses tmp as scratch space for A*x.
 * Requires AVX2 (for vbroadcastsd, vhaddpd, vextractf128, etc.)
 */

.text
.globl gesummv
.type gesummv, @function

gesummv:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to convenient registers */
    movq    %rdi, %rbx            # n
    movq    %rsi, %r11            # A (will become row pointer for A)
    movq    %rdx, %r12            # B (will become row pointer for B)
    movq    %rcx, %r14            # tmp
    movq    %r8,  %r15            # x
    /* r9 = y */

    /* Save alpha and beta in xmm registers, then broadcast to ymm */
    vmovapd %xmm0, %xmm2          # save alpha in xmm2
    vmovapd %xmm1, %xmm3          # save beta in xmm3
    vbroadcastsd %xmm2, %ymm2     # ymm2 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm3, %ymm3     # ymm3 = [beta, beta, beta, beta]

    /* Compute stride = n * 8 (bytes per row) */
    movq    %rbx, %r13
    shlq    $3, %r13              # r13 = n * 8

    /* Compute vector loop limit in bytes: largest multiple of 4 <= n, times 8 */
    movq    %rbx, %r10
    andq    $-4, %r10             # r10 = n_vec (multiple of 4 elements)
    shlq    $3, %r10              # r10 = n_vec * 8 (bytes)

    /* ============================================================
     * Step 1: tmp = A * x
     * ============================================================ */
    xorq    %rax, %rax            # i = 0
.loop_A:
    cmpq    %rbx, %rax
    jge     .done_A

    /* Vector accumulator */
    vxorpd  %ymm4, %ymm4, %ymm4
    xorq    %rdx, %rdx            # j (byte offset) = 0

    /* Vectorized inner loop (4 doubles per iteration) */
.inner_A_vec:
    cmpq    %r10, %rdx
    jge     .inner_A_vec_done

    vmovupd (%r11,%rdx), %ymm5    # load 4 elements of A row
    vmovupd (%r15,%rdx), %ymm6    # load 4 elements of x
    vmulpd  %ymm5, %ymm6, %ymm5   # multiply
    vaddpd  %ymm5, %ymm4, %ymm4   # accumulate

    addq    $32, %rdx             # advance by 4*8 bytes
    jmp     .inner_A_vec

.inner_A_vec_done:
    /* Scalar remainder loop */
    vxorpd  %xmm7, %xmm7, %xmm7   # scalar accumulator
.inner_A_scalar:
    cmpq    %r13, %rdx            # compare byte offset to row length in bytes
    jge     .horizontal_sum_A

    vmovsd  (%r11,%rdx), %xmm5
    vmovsd  (%r15,%rdx), %xmm6
    vmulsd  %xmm5, %xmm6, %xmm5
    vaddsd  %xmm5, %xmm7, %xmm7
    addq    $8, %rdx
    jmp     .inner_A_scalar

.horizontal_sum_A:
    /* Horizontal sum of ymm4 (AVX2 style) */
    vhaddpd %ymm4, %ymm4, %ymm4   # [a0+a1, a2+a3, a4+a5, a6+a7]
    vhaddpd %ymm4, %ymm4, %ymm4   # [a0+a1+a2+a3, a4+a5+a6+a7, ...]
    vextractf128 $1, %ymm4, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4   # add high 128 low double to low 128 low double
    /* Now add scalar remainder */
    vaddsd  %xmm7, %xmm4, %xmm4

    /* Store to tmp[i] */
    vmovsd  %xmm4, (%r14,%rax,8)

    /* Next row */
    addq    $1, %rax
    addq    %r13, %r11            # advance A row pointer by stride
    jmp     .loop_A

.done_A:
    /* ============================================================
     * Step 2: y = alpha * tmp
     * ============================================================ */
    xorq    %rax, %rax
.scale_loop:
    cmpq    %rbx, %rax
    jge     .done_scale

    vmovsd  (%r14,%rax,8), %xmm4  # load tmp[i]
    vmulsd  %xmm2, %xmm4, %xmm4   # multiply by alpha
    vmovsd  %xmm4, (%r9,%rax,8)   # store to y[i]

    addq    $1, %rax
    jmp     .scale_loop

.done_scale:
    /* ============================================================
     * Step 3: y += beta * (B * x)
     * ============================================================ */
    xorq    %rax, %rax            # i = 0
.loop_B:
    cmpq    %rbx, %rax
    jge     .done_B

    vxorpd  %ymm4, %ymm4, %ymm4
    xorq    %rdx, %rdx            # j = 0

.inner_B_vec:
    cmpq    %r10, %rdx
    jge     .inner_B_vec_done

    vmovupd (%r12,%rdx), %ymm5    # load 4 elements of B row
    vmovupd (%r15,%rdx), %ymm6    # load 4 elements of x
    vmulpd  %ymm5, %ymm6, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    addq    $32, %rdx
    jmp     .inner_B_vec

.inner_B_vec_done:
    vxorpd  %xmm7, %xmm7, %xmm7
.inner_B_scalar:
    cmpq    %r13, %rdx            # compare byte offset to row length in bytes
    jge     .horizontal_sum_B

    vmovsd  (%r12,%rdx), %xmm5
    vmovsd  (%r15,%rdx), %xmm6
    vmulsd  %xmm5, %xmm6, %xmm5
    vaddsd  %xmm5, %xmm7, %xmm7
    addq    $8, %rdx
    jmp     .inner_B_scalar

.horizontal_sum_B:
    vhaddpd %ymm4, %ymm4, %ymm4
    vhaddpd %ymm4, %ymm4, %ymm4
    vextractf128 $1, %ymm4, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm7, %xmm4, %xmm4   # dot product in xmm4

    /* Multiply by beta */
    vmulsd  %xmm3, %xmm4, %xmm4

    /* Add to y[i] */
    vmovsd  (%r9,%rax,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r9,%rax,8)

    /* Next row */
    addq    $1, %rax
    addq    %r13, %r12            # advance B row pointer
    jmp     .loop_B

.done_B:
    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gesummv, .-gesummv
