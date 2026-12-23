.section .text
.globl bicg
.type bicg, @function
bicg:
    /* Save r from stack before pushing callee-saved registers */
    movq    8(%rsp), %r10          /* r */

    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Copy arguments to callee-saved registers */
    movq    %rdi, %r12             /* m */
    movq    %rsi, %rbx             /* n (row counter for pass 1) */
    movq    %rdx, %r13             /* A */
    movq    %rcx, %r14             /* s */
    movq    %r8,  %r15             /* q */
    movq    %r9,  %rbp             /* p */
    /* r is in %r10 */

    /* ------------------------------------------------------------
     * Pass 1: q = A * p
     * ---------------------------------------------------------- */
    movq    %r13, %r11             /* row_ptr = A */
    testq   %rbx, %rbx
    jz      .pass1_done            /* n >= 1 per spec, but safe */

.pass1_row_loop:
    vxorpd  %ymm0, %ymm0, %ymm0    /* accumulator = 0 */
    movq    %r12, %rcx
    shrq    $2, %rcx               /* rcx = m / 4 */
    movq    %r11, %r8              /* A_ptr = row_ptr */
    movq    %rbp, %r9              /* p_ptr = p */
    testq   %rcx, %rcx
    jz      .pass1_scalar

.pass1_vec_loop:
    vmovupd (%r8), %ymm1           /* load 4 doubles from A */
    vmovupd (%r9), %ymm2           /* load 4 doubles from p */
    vmulpd  %ymm1, %ymm2, %ymm1    /* multiply */
    vaddpd  %ymm1, %ymm0, %ymm0    /* accumulate */
    addq    $32, %r8               /* advance A_ptr */
    addq    $32, %r9               /* advance p_ptr */
    decq    %rcx
    jnz     .pass1_vec_loop

.pass1_scalar:
    movq    %r12, %rdx
    andq    $3, %rdx               /* remainder = m % 4 */
    testq   %rdx, %rdx
    jz      .pass1_hsum

.pass1_scalar_loop:
    vmovsd  (%r8), %xmm1
    vmulsd  (%r9), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0    /* accumulate into low lane */
    addq    $8, %r8
    addq    $8, %r9
    decq    %rdx
    jnz     .pass1_scalar_loop

.pass1_hsum:
    /* Horizontal sum of ymm0 (4 doubles) */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15)          /* store q[i] */

    leaq    (%r11,%r12,8), %r11    /* row_ptr += m*8 */
    addq    $8, %r15               /* q++ */
    decq    %rbx
    jnz     .pass1_row_loop

.pass1_done:

    /* ------------------------------------------------------------
     * Pass 2: s = A^T * r
     * ---------------------------------------------------------- */
    /* Zero s */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r12, %rcx
    shrq    $2, %rcx               /* rcx = m / 4 */
    movq    %r14, %r8              /* s_ptr = s */
    testq   %rcx, %rcx
    jz      .zero_scalar

.zero_vec_loop:
    vmovupd %ymm0, (%r8)
    addq    $32, %r8
    decq    %rcx
    jnz     .zero_vec_loop

.zero_scalar:
    movq    %r12, %rcx
    andq    $3, %rcx               /* remainder = m % 4 */
    testq   %rcx, %rcx
    jz      .zero_done

.zero_scalar_loop:
    vmovsd  %xmm0, (%r8)
    addq    $8, %r8
    decq    %rcx
    jnz     .zero_scalar_loop

.zero_done:

    /* Row loop for pass 2 */
    movq    %rsi, %rbx             /* row counter = n (rsi still holds n) */
    movq    %r13, %r11             /* row_ptr = A */

.pass2_row_loop:
    vmovsd  (%r10), %xmm1          /* load r_i */
    vbroadcastsd %xmm1, %ymm1      /* broadcast to 4 lanes */

    movq    %r12, %rcx
    shrq    $2, %rcx               /* rcx = m / 4 */
    movq    %r11, %r8              /* A_ptr = row_ptr */
    movq    %r14, %r9              /* s_ptr = s */
    testq   %rcx, %rcx
    jz      .pass2_scalar

.pass2_vec_loop:
    vmovupd (%r8), %ymm2           /* load A[i][j:j+3] */
    vmulpd  %ymm1, %ymm2, %ymm2    /* multiply by r_i */
    vaddpd  (%r9), %ymm2, %ymm2    /* add s[j:j+3] */
    vmovupd %ymm2, (%r9)           /* store back */
    addq    $32, %r8
    addq    $32, %r9
    decq    %rcx
    jnz     .pass2_vec_loop

.pass2_scalar:
    movq    %r12, %rcx
    andq    $3, %rcx               /* remainder = m % 4 */
    testq   %rcx, %rcx
    jz      .pass2_row_done

.pass2_scalar_loop:
    vmovsd  (%r8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r9), %xmm2, %xmm2
    vmovsd  %xmm2, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jnz     .pass2_scalar_loop

.pass2_row_done:
    leaq    (%r11,%r12,8), %r11    /* row_ptr += m*8 */
    addq    $8, %r10               /* r++ */
    decq    %rbx
    jnz     .pass2_row_loop

    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size bicg, .-bicg
