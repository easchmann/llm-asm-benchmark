.section .text
.globl gemver
.type gemver, @function
gemver:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load stack arguments (after 40 bytes of pushes) */
    movq    48(%rsp), %r10          /* w */
    movq    56(%rsp), %r11          /* x */
    movq    64(%rsp), %rbx          /* y */
    movq    72(%rsp), %r12          /* z */

    /* Registers on entry:
       %rdi = n, %rsi = A, %rdx = u1, %rcx = v1, %r8 = u2, %r9 = v2
       %xmm0 = alpha, %xmm1 = beta
    */

    /* Vector loop limit: n & -4 */
    movq    %rdi, %r15
    andq    $-4, %r15

    /* Row index and current row pointer */
    xorq    %r14, %r14              /* row index = 0 */
    movq    %rsi, %r13              /* current row = A */

    /* ============================================================
     * Step 1: A = A + u1*v1^T + u2*v2^T
     * ============================================================ */
.L_step1_row_loop:
    cmpq    %rdi, %r14
    jge     .L_step1_done

    /* Broadcast u1[i] and u2[i] */
    vmovsd  (%rdx, %r14, 8), %xmm2
    vmovsd  (%r8, %r14, 8), %xmm3
    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3

    xorq    %rax, %rax              /* column index */
.L_step1_col_vec_loop:
    cmpq    %r15, %rax
    jge     .L_step1_col_scalar

    /* Load v1, v2, A chunks */
    vmovupd (%rcx, %rax, 8), %ymm4  /* v1 */
    vmovupd (%r9, %rax, 8), %ymm5   /* v2 */
    vmovupd (%r13, %rax, 8), %ymm6  /* A */

    /* Compute u1*v1 + u2*v2 */
    vmulpd  %ymm4, %ymm2, %ymm7     /* u1*v1 */
    vmulpd  %ymm5, %ymm3, %ymm4     /* u2*v2 (reuse ymm4) */
    vaddpd  %ymm4, %ymm7, %ymm7     /* sum */
    vaddpd  %ymm6, %ymm7, %ymm6     /* A += sum */
    vmovupd %ymm6, (%r13, %rax, 8)  /* store */

    addq    $4, %rax
    jmp     .L_step1_col_vec_loop

.L_step1_col_scalar:
    cmpq    %rdi, %rax
    jge     .L_step1_row_next

    /* Scalar tail: u1[i] in xmm2, u2[i] in xmm3 */
.L_step1_col_scalar_loop:
    movsd   (%rcx, %rax, 8), %xmm4  /* v1[j] */
    movsd   (%r9, %rax, 8), %xmm5   /* v2[j] */
    movsd   (%r13, %rax, 8), %xmm6  /* A[i][j] */

    mulsd   %xmm2, %xmm4            /* u1[i]*v1[j] */
    mulsd   %xmm3, %xmm5            /* u2[i]*v2[j] */
    addsd   %xmm5, %xmm4
    addsd   %xmm6, %xmm4
    movsd   %xmm4, (%r13, %rax, 8)

    addq    $1, %rax
    cmpq    %rdi, %rax
    jl      .L_step1_col_scalar_loop

.L_step1_row_next:
    leaq    (%r13, %rdi, 8), %r13   /* advance row by n*8 bytes */
    incq    %r14
    jmp     .L_step1_row_loop

.L_step1_done:
    /* ============================================================
     * Step 2: x += beta * A^T * y
     * ============================================================ */
    movq    %rsi, %r13              /* reset row pointer to A */
    xorq    %r14, %r14              /* row index = 0 */
    vbroadcastsd %xmm1, %ymm1       /* broadcast beta */

.L_step2_row_loop:
    cmpq    %rdi, %r14
    jge     .L_step2_done

    /* t = beta * y[j] */
    vmovsd  (%rbx, %r14, 8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2     /* beta * y[j] */
    vbroadcastsd %xmm2, %ymm2       /* broadcast t */

    xorq    %rax, %rax
.L_step2_col_vec_loop:
    cmpq    %r15, %rax
    jge     .L_step2_col_scalar

    vmovupd (%r13, %rax, 8), %ymm3  /* A[j][i:i+3] */
    vmovupd (%r11, %rax, 8), %ymm4  /* x[i:i+3] */
    vmulpd  %ymm3, %ymm2, %ymm3     /* t * A */
    vaddpd  %ymm3, %ymm4, %ymm4     /* x += t*A */
    vmovupd %ymm4, (%r11, %rax, 8)

    addq    $4, %rax
    jmp     .L_step2_col_vec_loop

.L_step2_col_scalar:
    cmpq    %rdi, %rax
    jge     .L_step2_row_next

    /* Scalar tail: t in xmm2 */
.L_step2_col_scalar_loop:
    movsd   (%r13, %rax, 8), %xmm3
    movsd   (%r11, %rax, 8), %xmm4
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%r11, %rax, 8)
    addq    $1, %rax
    cmpq    %rdi, %rax
    jl      .L_step2_col_scalar_loop

.L_step2_row_next:
    leaq    (%r13, %rdi, 8), %r13
    incq    %r14
    jmp     .L_step2_row_loop

.L_step2_done:
    /* ============================================================
     * Step 3: x += z
     * ============================================================ */
    xorq    %rax, %rax
.L_step3_vec_loop:
    cmpq    %r15, %rax
    jge     .L_step3_scalar
    vmovupd (%r11, %rax, 8), %ymm2
    vmovupd (%r12, %rax, 8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11, %rax, 8)
    addq    $4, %rax
    jmp     .L_step3_vec_loop

.L_step3_scalar:
    cmpq    %rdi, %rax
    jge     .L_step3_done
.L_step3_scalar_loop:
    movsd   (%r11, %rax, 8), %xmm2
    addsd   (%r12, %rax, 8), %xmm2
    movsd   %xmm2, (%r11, %rax, 8)
    addq    $1, %rax
    cmpq    %rdi, %rax
    jl      .L_step3_scalar_loop

.L_step3_done:
    /* ============================================================
     * Step 4: w += alpha * A * x
     * ============================================================ */
    movq    %rsi, %r13              /* reset row pointer to A */
    xorq    %r14, %r14              /* row index = 0 */
    vbroadcastsd %xmm0, %ymm0       /* broadcast alpha */

.L_step4_row_loop:
    cmpq    %rdi, %r14
    jge     .L_step4_done

    /* Dot product of row A[i] with x */
    vxorpd  %ymm2, %ymm2, %ymm2     /* vector accumulator */

    xorq    %rax, %rax
.L_step4_col_vec_loop:
    cmpq    %r15, %rax
    jge     .L_step4_col_scalar

    vmovupd (%r13, %rax, 8), %ymm3  /* A[i][j:j+3] */
    vmovupd (%r11, %rax, 8), %ymm4  /* x[j:j+3] */
    vmulpd  %ymm3, %ymm4, %ymm3     /* product */
    vaddpd  %ymm3, %ymm2, %ymm2     /* accumulate */
    addq    $4, %rax
    jmp     .L_step4_col_vec_loop

.L_step4_col_scalar:
    /* Scalar tail for dot product */
    vxorpd  %xmm3, %xmm3, %xmm3     /* scalar accumulator */
    cmpq    %rdi, %rax
    jge     .L_step4_dot_done
.L_step4_col_scalar_loop:
    movsd   (%r13, %rax, 8), %xmm4
    movsd   (%r11, %rax, 8), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3
    addq    $1, %rax
    cmpq    %rdi, %rax
    jl      .L_step4_col_scalar_loop

.L_step4_dot_done:
    /* Horizontal sum of ymm2 (4 lanes) */
    vextractf128 $1, %ymm2, %xmm4   /* high 128 bits */
    vaddpd  %xmm4, %xmm2, %xmm2     /* add high to low */
    vhaddpd %xmm2, %xmm2, %xmm2     /* sum two lanes */
    /* Add scalar tail */
    addsd   %xmm3, %xmm2
    /* Multiply by alpha */
    mulsd   %xmm0, %xmm2
    /* Add to w[i] */
    addsd   (%r10, %r14, 8), %xmm2
    movsd   %xmm2, (%r10, %r14, 8)

    /* Next row */
    leaq    (%r13, %rdi, 8), %r13
    incq    %r14
    jmp     .L_step4_row_loop

.L_step4_done:
    /* Clean up */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
.size gemver, .-gemver
