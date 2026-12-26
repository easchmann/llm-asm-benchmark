/* gemver.S - x86-64 AVX2 implementation of gemver kernel */
.section .text
.globl gemver
.type gemver, @function
gemver:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load stack arguments (w, x, y, z) after the 5 pushes (40 bytes) */
    movq    48(%rsp), %r10          /* w */
    movq    56(%rsp), %r11          /* x */
    movq    64(%rsp), %rbx          /* y */
    movq    72(%rsp), %r12          /* z */

    /* Registers on entry:
       rdi = n, xmm0 = alpha, xmm1 = beta
       rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    */

    /* r15 = n rounded down to multiple of 4 */
    movq    %rdi, %r15
    andq    $-4, %r15

    /* Keep alpha in xmm0, beta in xmm1 */

    /* ================================================================
     * Step 1: A += u1*v1^T + u2*v2^T
     * ================================================================ */
    movq    %rsi, %r13              /* r13 = current row of A */
    xorq    %r14, %r14              /* r14 = row index i */

.L_step1_row:
    cmpq    %rdi, %r14
    jge     .L_step1_done

    /* Broadcast u1[i] and u2[i] */
    vmovsd  (%rdx, %r14, 8), %xmm2  /* u1[i] */
    vmovsd  (%r8, %r14, 8), %xmm3   /* u2[i] */
    vbroadcastsd %xmm2, %ymm2       /* ymm2 = u1[i] */
    vbroadcastsd %xmm3, %ymm3       /* ymm3 = u2[i] */

    xorq    %rax, %rax              /* column index j */

.L_step1_col_vec:
    cmpq    %r15, %rax
    jge     .L_step1_col_scalar

    /* Load v1[j:j+3], v2[j:j+3] */
    vmovupd (%rcx, %rax, 8), %ymm4  /* v1 */
    vmovupd (%r9, %rax, 8), %ymm5   /* v2 */

    /* Load A[i][j:j+3] */
    vmovupd (%r13, %rax, 8), %ymm6  /* A */

    /* u1*v1 + u2*v2 */
    vmulpd  %ymm2, %ymm4, %ymm4     /* u1 * v1 */
    vmulpd  %ymm3, %ymm5, %ymm5     /* u2 * v2 */
    vaddpd  %ymm5, %ymm4, %ymm4     /* u1*v1 + u2*v2 */

    /* A += ... */
    vaddpd  %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%r13, %rax, 8)

    addq    $4, %rax
    jmp     .L_step1_col_vec

.L_step1_col_scalar:
    cmpq    %rdi, %rax
    jge     .L_step1_row_next

    /* Scalar tail using low 64 bits of xmm2/xmm3 (u1[i], u2[i]) */
    movsd   (%rcx, %rax, 8), %xmm4  /* v1[j] */
    movsd   (%r9, %rax, 8), %xmm5   /* v2[j] */
    mulsd   %xmm2, %xmm4            /* u1 * v1 */
    mulsd   %xmm3, %xmm5            /* u2 * v2 */
    addsd   %xmm5, %xmm4            /* sum */
    addsd   (%r13, %rax, 8), %xmm4  /* A + sum */
    movsd   %xmm4, (%r13, %rax, 8)  /* store */

    addq    $1, %rax
    jmp     .L_step1_col_scalar

.L_step1_row_next:
    /* Advance to next row: r13 += 8*n */
    leaq    (%r13, %rdi, 8), %r13
    incq    %r14
    jmp     .L_step1_row

.L_step1_done:

    /* ================================================================
     * Step 2: x += beta * A^T * y   (A is now updated)
     * ================================================================ */
    xorq    %r14, %r14              /* row index r = 0 */
    movq    %rsi, %r13              /* r13 = base of A */

.L_step2_row:
    cmpq    %rdi, %r14
    jge     .L_step2_done

    /* t = beta * y[r] */
    vmovsd  (%rbx, %r14, 8), %xmm2  /* y[r] */
    mulsd   %xmm1, %xmm2            /* beta * y[r] */
    vbroadcastsd %xmm2, %ymm2       /* broadcast t */

    xorq    %rax, %rax              /* column index c */

.L_step2_col_vec:
    cmpq    %r15, %rax
    jge     .L_step2_col_scalar

    vmovupd (%r13, %rax, 8), %ymm3  /* A[r][c:c+3] */
    vmovupd (%r11, %rax, 8), %ymm4  /* x[c:c+3] */

    vmulpd  %ymm2, %ymm3, %ymm3     /* t * A */
    vaddpd  %ymm3, %ymm4, %ymm4     /* x += ... */
    vmovupd %ymm4, (%r11, %rax, 8)

    addq    $4, %rax
    jmp     .L_step2_col_vec

.L_step2_col_scalar:
    cmpq    %rdi, %rax
    jge     .L_step2_row_next

    movsd   (%r13, %rax, 8), %xmm3  /* A[r][c] */
    mulsd   %xmm2, %xmm3            /* t * A */
    addsd   (%r11, %rax, 8), %xmm3  /* x += ... */
    movsd   %xmm3, (%r11, %rax, 8)

    addq    $1, %rax
    jmp     .L_step2_col_scalar

.L_step2_row_next:
    leaq    (%r13, %rdi, 8), %r13
    incq    %r14
    jmp     .L_step2_row

.L_step2_done:

    /* ================================================================
     * Step 3: x += z
     * ================================================================ */
    xorq    %rax, %rax

.L_step3_vec:
    cmpq    %r15, %rax
    jge     .L_step3_scalar

    vmovupd (%r11, %rax, 8), %ymm2  /* x */
    vmovupd (%r12, %rax, 8), %ymm3  /* z */
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11, %rax, 8)

    addq    $4, %rax
    jmp     .L_step3_vec

.L_step3_scalar:
    cmpq    %rdi, %rax
    jge     .L_step3_done

    movsd   (%r11, %rax, 8), %xmm2
    addsd   (%r12, %rax, 8), %xmm2
    movsd   %xmm2, (%r11, %rax, 8)

    addq    $1, %rax
    jmp     .L_step3_scalar

.L_step3_done:

    /* ================================================================
     * Step 4: w += alpha * A * x   (A updated, x updated)
     * ================================================================ */
    xorq    %r14, %r14              /* row index i = 0 */
    movq    %rsi, %r13              /* r13 = base of A */
    vxorpd  %xmm5, %xmm5, %xmm5     /* scalar accumulator = 0 */

.L_step4_row:
    cmpq    %rdi, %r14
    jge     .L_step4_done

    vxorpd  %ymm2, %ymm2, %ymm2     /* vector accumulator (4 lanes) */
    vxorpd  %xmm5, %xmm5, %xmm5     /* clear scalar accumulator */

    xorq    %rax, %rax

.L_step4_col_vec:
    cmpq    %r15, %rax
    jge     .L_step4_col_scalar

    vmovupd (%r13, %rax, 8), %ymm3  /* A[i][c:c+3] */
    vmovupd (%r11, %rax, 8), %ymm4  /* x[c:c+3] */
    vmulpd  %ymm3, %ymm4, %ymm3     /* A * x */
    vaddpd  %ymm3, %ymm2, %ymm2     /* accumulate */

    addq    $4, %rax
    jmp     .L_step4_col_vec

.L_step4_col_scalar:
    cmpq    %rdi, %rax
    jge     .L_step4_reduce

    movsd   (%r13, %rax, 8), %xmm3
    mulsd   (%r11, %rax, 8), %xmm3
    addsd   %xmm3, %xmm5            /* scalar accumulation */

    addq    $1, %rax
    jmp     .L_step4_col_scalar

.L_step4_reduce:
    /* Horizontal sum of ymm2 (4 doubles) */
    vextractf128 $1, %ymm2, %xmm3   /* high 128 bits */
    vaddpd  %xmm3, %xmm2, %xmm2     /* add low and high */
    vhaddpd %xmm2, %xmm2, %xmm2     /* sum adjacent pairs -> total in low 64 bits */
    addsd   %xmm5, %xmm2            /* add scalar tail */

    /* Multiply by alpha and add to w[i] */
    mulsd   %xmm0, %xmm2            /* alpha * dot */
    addsd   (%r10, %r14, 8), %xmm2  /* w[i] += ... */
    movsd   %xmm2, (%r10, %r14, 8)

    /* Next row */
    leaq    (%r13, %rdi, 8), %r13
    incq    %r14
    jmp     .L_step4_row

.L_step4_done:

    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    vzeroupper
    ret

.size gemver, .-gemver
