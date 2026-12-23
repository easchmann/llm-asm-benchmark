/* gesummv.S - AVX implementation of gesummv */
.text
.balign 16
.globl gesummv
.type gesummv, @function

gesummv:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Align stack to 16 bytes and allocate space for XMM6/XMM7 (32 bytes) */
    subq    $32, %rsp

    /* Save XMM6, XMM7 (used for alpha, beta) */
    vmovdqa %xmm6, (%rsp)
    vmovdqa %xmm7, 16(%rsp)

    /* Move arguments to convenient registers */
    movq    %rdi, %r10            /* n */
    movq    %r8,  %r12            /* x */
    movq    %rsi, %r13            /* A */
    movq    %rdx, %r14            /* B */
    movq    %rcx, %r15            /* tmp */
    movq    %r9,  %rbx            /* y */

    /* row_stride = n * 8 */
    leaq    (,%r10,8), %r11       /* row_stride = n * 8 */

    /* vector_limit = n & ~3 */
    movq    %r10, %r8
    andq    $-4, %r8

    /* Save alpha, beta in callee-saved XMM registers */
    vmovq   %xmm0, %xmm6          /* alpha */
    vmovq   %xmm1, %xmm7          /* beta */

    /* Outer loop initialization */
    xorq    %rbp, %rbp            /* i = 0 */
    movq    %r13, %rax            /* current A row pointer */
    movq    %r14, %rdx            /* current B row pointer */

.outer_loop:
    /* Zero vector accumulators */
    vxorpd  %ymm0, %ymm0, %ymm0   /* tmp_vec accumulator */
    vxorpd  %ymm1, %ymm1, %ymm1   /* y_vec accumulator */
    xorq    %rcx, %rcx            /* j = 0 */

.inner_vector_loop:
    cmpq    %r8, %rcx
    jge     .horizontal_reduce_vec

    /* Load 4 elements of x, A, B */
    vmovupd (%r12,%rcx,8), %ymm2
    vmovupd (%rax,%rcx,8), %ymm3
    vmovupd (%rdx,%rcx,8), %ymm4

    /* Multiply */
    vmulpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm2, %ymm4, %ymm4

    /* Accumulate */
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm1, %ymm1

    addq    $4, %rcx
    jmp     .inner_vector_loop

.horizontal_reduce_vec:
    /* Horizontal reduction of ymm0 -> xmm0 (tmp_vec) */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vshufpd $1, %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    /* Horizontal reduction of ymm1 -> xmm1 (y_vec) */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vshufpd $1, %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    /* Scalar remainder accumulators */
    vxorpd  %xmm2, %xmm2, %xmm2   /* tmp_rem */
    vxorpd  %xmm3, %xmm3, %xmm3   /* y_rem */

.inner_scalar_loop:
    cmpq    %r10, %rcx
    jge     .combine

    /* Scalar remainder */
    movsd   (%r12,%rcx,8), %xmm4          /* x[j] */
    movsd   (%rax,%rcx,8), %xmm5          /* A[i][j] */
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm2                  /* tmp_rem */

    movsd   (%rdx,%rcx,8), %xmm5          /* B[i][j] */
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm3                  /* y_rem */

    incq    %rcx
    jmp     .inner_scalar_loop

.combine:
    /* Combine vector and scalar parts */
    addsd   %xmm2, %xmm0                  /* tmp_i = tmp_vec + tmp_rem */
    addsd   %xmm3, %xmm1                  /* y_i   = y_vec   + y_rem   */

    /* Store tmp[i] */
    movsd   %xmm0, (%r15,%rbp,8)

    /* y[i] = alpha * tmp_i + beta * y_i */
    mulsd   %xmm6, %xmm0          /* alpha * tmp_i */
    mulsd   %xmm7, %xmm1          /* beta * y_i */
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rbx,%rbp,8)

    /* Advance to next row */
    addq    %r11, %rax
    addq    %r11, %rdx
    incq    %rbp
    cmpq    %r10, %rbp
    jl      .outer_loop

    /* Epilogue */
    vzeroupper

    /* Restore XMM6, XMM7 */
    vmovdqa (%rsp), %xmm6
    vmovdqa 16(%rsp), %xmm7
    addq    $32, %rsp

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gesummv, .-gesummv
