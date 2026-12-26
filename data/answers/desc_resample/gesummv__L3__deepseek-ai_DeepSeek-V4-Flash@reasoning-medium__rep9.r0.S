/* gesummv: y = alpha*A*x + beta*B*x, with tmp as scratch */
    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    /* Save callee-saved registers */
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Allocate 16 bytes for alpha and beta */
    subq    $16, %rsp
    movsd   %xmm0, (%rsp)      /* alpha */
    movsd   %xmm1, 8(%rsp)     /* beta */

    /* Move arguments to callee-saved registers */
    movq    %rdi, %r12         /* n */
    movq    %rsi, %r13         /* A */
    movq    %rdx, %r14         /* B */
    movq    %rcx, %r15         /* tmp */
    movq    %r8,  %rbx         /* x */
    movq    %r9,  %rbp         /* y */

    /* -------------------------------------------------------------
       Loop 1: compute tmp[i] = sum_j A[i][j] * x[j]
       ------------------------------------------------------------- */
    movq    %r12, %r8          /* row counter */
    movq    %r13, %r9          /* row_ptr = A */
    movq    %r15, %r10         /* tmp_ptr = tmp */

.L1_loop:
    vxorpd  %ymm0, %ymm0, %ymm0   /* vector accumulator */
    xorpd   %xmm5, %xmm5           /* scalar remainder accumulator */

    /* vector loop over columns, sets of 4 */
    movq    $0, %rdx               /* j = 0 */
    movq    %rbx, %rsi             /* x_ptr = x */
    movq    %r12, %rax
    subq    $3, %rax
    jle     .L1_remainder_only     /* if n < 4, skip vector loop */

.L1_vec_loop:
    vmovupd (%r9,%rdx,8), %ymm1    /* A[i][j..j+3] */
    vmovupd (%rsi,%rdx,8), %ymm2   /* x[j..j+3] */
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rdx
    movq    %r12, %rcx
    subq    %rdx, %rcx             /* n - j */
    cmpq    $4, %rcx
    jge     .L1_vec_loop

.L1_remainder_only:
    cmpq    %rdx, %r12
    jle     .L1_done_row

.L1_scalar_loop:
    movsd   (%r9,%rdx,8), %xmm1
    movsd   (%rsi,%rdx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm5
    incq    %rdx
    cmpq    %rdx, %r12
    jg      .L1_scalar_loop

.L1_done_row:
    /* reduce vector accumulator and add scalar remainder */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm5, %xmm5
    vmovsd  %xmm5, (%r10)

    /* next row */
    addq    $8, %r10
    leaq    (%r9,%r12,8), %r9      /* row_ptr += n*8 */
    decq    %r8
    jnz     .L1_loop

    /* -------------------------------------------------------------
       Loop 2: compute y[i] = alpha * tmp[i] + beta * sum_j B[i][j] * x[j]
       ------------------------------------------------------------- */
    movq    %r14, %r9          /* row_ptr = B */
    movq    %rbp, %r10         /* y_ptr = y */
    movq    %r15, %r11         /* tmp_ptr = tmp */
    movq    %r12, %r8          /* row counter */

.L2_loop:
    vxorpd  %ymm0, %ymm0, %ymm0   /* vector accumulator for B */
    xorpd   %xmm5, %xmm5           /* scalar remainder for B */

    /* vector loop over columns */
    movq    $0, %rdx
    movq    %rbx, %rsi             /* x_ptr = x */
    movq    %r12, %rax
    subq    $3, %rax
    jle     .L2_remainder_only

.L2_vec_loop:
    vmovupd (%r9,%rdx,8), %ymm1    /* B[i][j..j+3] */
    vmovupd (%rsi,%rdx,8), %ymm2   /* x[j..j+3] */
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rdx
    movq    %r12, %rcx
    subq    %rdx, %rcx
    cmpq    $4, %rcx
    jge     .L2_vec_loop

.L2_remainder_only:
    cmpq    %rdx, %r12
    jle     .L2_done_row

.L2_scalar_loop:
    movsd   (%r9,%rdx,8), %xmm1
    movsd   (%rsi,%rdx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm5
    incq    %rdx
    cmpq    %rdx, %r12
    jg      .L2_scalar_loop

.L2_done_row:
    /* reduce vector accumulator -> dot_B */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm5, %xmm5      /* xmm5 = dot_B */

    /* y = alpha * tmp_i + beta * dot_B */
    movsd   (%rsp), %xmm0            /* alpha */
    movsd   8(%rsp), %xmm1           /* beta */
    movsd   (%r11), %xmm2            /* tmp_i */
    mulsd   %xmm2, %xmm0
    mulsd   %xmm5, %xmm1
    addsd   %xmm1, %xmm0
    vmovsd  %xmm0, (%r10)

    /* next row */
    addq    $8, %r10
    addq    $8, %r11
    leaq    (%r9,%r12,8), %r9       /* row_ptr += n*8 */
    decq    %r8
    jnz     .L2_loop

    /* restore stack and callee-saved registers */
    vzeroupper
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
