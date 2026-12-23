.section .text
.align 16
.globl gemver
.type gemver, @function
gemver:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load stack arguments (after 5 pushes = 40 bytes) */
    movq    48(%rsp), %r10       /* w */
    movq    56(%rsp), %r11       /* x */
    movq    64(%rsp), %rbx       /* y */
    movq    72(%rsp), %r12       /* z */

    /* rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
       xmm0 = alpha, xmm1 = beta */

    /* Keep alpha and beta in xmm registers */
    vmovapd %xmm0, %xmm5         /* alpha in xmm5 */
    vmovapd %xmm1, %xmm6         /* beta in xmm6 */

    /* r15 = n & -4 (multiple of 4) */
    movq    %rdi, %r15
    andq    $-4, %r15

    /* r13 = pointer to current row of A (starts at A) */
    movq    %rsi, %r13

    /* ============================================================
     * Step 1: A = A + u1*v1^T + u2*v2^T
     *   for i in 0..n-1:
     *     A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
     * ============================================================ */
    xorq    %r14, %r14           /* row index i = 0 */
.Lstep1_row_loop:
    cmpq    %rdi, %r14
    jge     .Lstep1_done

    /* Load u1[i] and u2[i], broadcast to ymm */
    vmovsd  (%rdx,%r14,8), %xmm0
    vbroadcastsd %xmm0, %ymm0    /* u1[i] */
    vmovsd  (%r8,%r14,8), %xmm0
    vbroadcastsd %xmm0, %ymm1    /* u2[i] */

    /* Inner loop over j (columns) */
    xorq    %rax, %rax
.Lstep1_vec_loop:
    cmpq    %r15, %rax
    jge     .Lstep1_scalar_loop

    /* Load A[i][j..j+3] */
    vmovupd (%r13,%rax,8), %ymm2
    /* Load v1[j..j+3] and v2[j..j+3] */
    vmovupd (%rcx,%rax,8), %ymm3
    vmovupd (%r9,%rax,8), %ymm4

    /* u1[i]*v1 + u2[i]*v2 */
    vmulpd  %ymm0, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)

    addq    $4, %rax
    jmp     .Lstep1_vec_loop

.Lstep1_scalar_loop:
    cmpq    %rdi, %rax
    jge     .Lstep1_next_row

    /* Scalar for remainder */
    vmovsd  (%r13,%rax,8), %xmm2
    vmovsd  (%rcx,%rax,8), %xmm3
    vmovsd  (%r9,%rax,8), %xmm4
    vmulsd  %xmm0, %xmm3, %xmm3
    vmulsd  %xmm1, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)

    incq    %rax
    jmp     .Lstep1_scalar_loop

.Lstep1_next_row:
    /* Advance r13 by n*8 bytes (one row) */
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    jmp     .Lstep1_row_loop

.Lstep1_done:

    /* ============================================================
     * Step 2: x = x + beta * A^T * y
     *   for j in 0..n-1:
     *     for i in 0..n-1:
     *       x[i] += beta * y[j] * A[j][i]
     * ============================================================ */
    /* beta already in xmm6 */
    movq    %rsi, %r13           /* r13 = A (row pointer) */
    xorq    %r14, %r14           /* j = 0 */
.Lstep2_row_loop:
    cmpq    %rdi, %r14
    jge     .Lstep2_done

    /* Load y[j] and compute beta*y[j] */
    vmovsd  (%rbx,%r14,8), %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm0    /* beta*y[j] */

    /* Inner loop over i (columns) */
    xorq    %rax, %rax
.Lstep2_vec_loop:
    cmpq    %r15, %rax
    jge     .Lstep2_scalar_loop

    /* Load x[i..i+3] and A[j][i..i+3] */
    vmovupd (%r11,%rax,8), %ymm1
    vmovupd (%r13,%rax,8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm1
    vmovupd %ymm1, (%r11,%rax,8)

    addq    $4, %rax
    jmp     .Lstep2_vec_loop

.Lstep2_scalar_loop:
    cmpq    %rdi, %rax
    jge     .Lstep2_next_row

    vmovsd  (%r11,%rax,8), %xmm1
    vmovsd  (%r13,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1
    vmovsd  %xmm1, (%r11,%rax,8)

    incq    %rax
    jmp     .Lstep2_scalar_loop

.Lstep2_next_row:
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    jmp     .Lstep2_row_loop

.Lstep2_done:

    /* ============================================================
     * Step 3: x = x + z
     * ============================================================ */
    xorq    %rax, %rax
.Lstep3_vec_loop:
    cmpq    %r15, %rax
    jge     .Lstep3_scalar_loop

    vmovupd (%r11,%rax,8), %ymm0
    vmovupd (%r12,%rax,8), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)

    addq    $4, %rax
    jmp     .Lstep3_vec_loop

.Lstep3_scalar_loop:
    cmpq    %rdi, %rax
    jge     .Lstep3_done

    vmovsd  (%r11,%rax,8), %xmm0
    vmovsd  (%r12,%rax,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    vmovsd  %xmm0, (%r11,%rax,8)

    incq    %rax
    jmp     .Lstep3_scalar_loop

.Lstep3_done:

    /* ============================================================
     * Step 4: w = w + alpha * A * x
     *   for i in 0..n-1:
     *     w[i] += alpha * sum_j A[i][j] * x[j]
     * ============================================================ */
    /* alpha in xmm5 */
    movq    %rsi, %r13           /* r13 = A row pointer */
    xorq    %r14, %r14           /* i = 0 */
.Lstep4_row_loop:
    cmpq    %rdi, %r14
    jge     .Lstep4_done

    /* Initialize dot product accumulator (4 lanes) */
    vxorpd  %ymm0, %ymm0, %ymm0
    /* Scalar accumulator for tail */
    vxorpd  %xmm3, %xmm3, %xmm3

    xorq    %rax, %rax
.Lstep4_vec_loop:
    cmpq    %r15, %rax
    jge     .Lstep4_scalar_loop

    vmovupd (%r13,%rax,8), %ymm1   /* A[i][j..j+3] */
    vmovupd (%r11,%rax,8), %ymm2   /* x[j..j+3] */
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0

    addq    $4, %rax
    jmp     .Lstep4_vec_loop

.Lstep4_scalar_loop:
    cmpq    %rdi, %rax
    jge     .Lstep4_reduce

    vmovsd  (%r13,%rax,8), %xmm1
    vmovsd  (%r11,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm3   /* accumulate into scalar register */

    incq    %rax
    jmp     .Lstep4_scalar_loop

.Lstep4_reduce:
    /* Horizontal sum of ymm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    /* Now low 64 bits of xmm0 hold the vector sum */

    /* Add scalar tail */
    vaddsd  %xmm3, %xmm0, %xmm0

    /* Multiply by alpha */
    vmulsd  %xmm5, %xmm0, %xmm0

    /* w[i] += alpha * dot */
    vmovsd  (%r10,%r14,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10,%r14,8)

    /* Next row */
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    jmp     .Lstep4_row_loop

.Lstep4_done:

    /* Epilogue */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemver, .-gemver
