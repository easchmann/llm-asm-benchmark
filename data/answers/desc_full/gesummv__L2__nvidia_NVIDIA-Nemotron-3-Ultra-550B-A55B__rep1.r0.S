.text
.globl gesummv
.type gesummv, @function

gesummv:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Argument assignment (System V AMD64 ABI):
       rdi = n, xmm0 = alpha, xmm1 = beta,
       rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    */
    movq    %rdi, %rbx          /* rbx = n (callee-saved) */
    movq    %rsi, %r12          /* r12 = A */
    movq    %rdx, %r13          /* r13 = B */
    movq    %rcx, %r14          /* r14 = tmp */
    movq    %r8,  %r15          /* r15 = x */
    /* r9 = y (caller-saved, keep in r9) */

    /* Broadcast alpha and beta to YMM registers for vectorized scaling */
    vbroadcastsd    %xmm0, %ymm2        /* ymm2 = alpha (4 copies) */
    vbroadcastsd    %xmm1, %ymm3        /* ymm3 = beta  (4 copies) */

    /* ------------------------------------------------------------
     * Step 1: tmp = A * x
     * ---------------------------------------------------------- */
    xorq    %rdi, %rdi                  /* i = 0 */
.L_outer_A:
    cmpq    %rbx, %rdi
    jge     .L_done_A

    /* Vector accumulator for dot product */
    vxorpd  %ymm0, %ymm0, %ymm0         /* ymm0 = 0 */
    vxorpd  %xmm5, %xmm5, %xmm5         /* xmm5 = scalar remainder sum */

    /* row_ptr = A + i * n * 8 */
    movq    %rdi, %rax
    imulq   %rbx, %rax                  /* rax = i * n */
    leaq    (%r12,%rax,8), %rsi         /* rsi = &A[i*n] */

    xorq    %rcx, %rcx                  /* j = 0 */
.L_inner_A:
    /* Vectorized loop: process 4 doubles per iteration */
    leaq    -4(%rbx), %rax
    cmpq    %rax, %rcx
    jg      .L_remainder_A

    vmovupd (%rsi,%rcx,8), %ymm1        /* load 4 elements of A row */
    vmovupd (%r15,%rcx,8), %ymm4        /* load 4 elements of x */
    vmulpd  %ymm4, %ymm1, %ymm1         /* multiply */
    vaddpd  %ymm1, %ymm0, %ymm0         /* accumulate */

    addq    $4, %rcx
    jmp     .L_inner_A

.L_remainder_A:
    /* Scalar remainder loop */
    cmpq    %rbx, %rcx
    jge     .L_store_tmp

    vmovsd  (%rsi,%rcx,8), %xmm1        /* load A[i*n+j] */
    vmovsd  (%r15,%rcx,8), %xmm4        /* load x[j] */
    vmulsd  %xmm4, %xmm1, %xmm1         /* multiply */
    vaddsd  %xmm1, %xmm5, %xmm5         /* accumulate in scalar register */

    incq    %rcx
    jmp     .L_remainder_A

.L_store_tmp:
    /* Horizontal sum of ymm0 (4 doubles) */
    vextractf128 $1, %ymm0, %xmm1       /* high 128 bits */
    vaddpd  %xmm1, %xmm0, %xmm0         /* add high and low halves */
    vhaddpd %xmm0, %xmm0, %xmm0         /* horizontal add: sum all 4 */
    /* Add scalar remainder */
    vaddsd  %xmm5, %xmm0, %xmm0
    /* Store result to tmp[i] */
    vmovsd  %xmm0, (%r14,%rdi,8)

    incq    %rdi
    jmp     .L_outer_A

.L_done_A:

    /* ------------------------------------------------------------
     * Step 2: y = alpha * tmp   (vectorized over i)
     * ---------------------------------------------------------- */
    xorq    %rdi, %rdi
.L_scale_loop:
    leaq    -4(%rbx), %rax
    cmpq    %rax, %rdi
    jg      .L_scale_remainder

    vmovupd (%r14,%rdi,8), %ymm0        /* load 4 tmp elements */
    vmulpd  %ymm2, %ymm0, %ymm0         /* multiply by alpha */
    vmovupd %ymm0, (%r9,%rdi,8)         /* store to y */

    addq    $4, %rdi
    jmp     .L_scale_loop

.L_scale_remainder:
    cmpq    %rbx, %rdi
    jge     .L_done_scale

    vmovsd  (%r14,%rdi,8), %xmm0        /* load tmp[i] */
    vmulsd  %xmm2, %xmm0, %xmm0         /* multiply by alpha (xmm2 = low 64 of ymm2) */
    vmovsd  %xmm0, (%r9,%rdi,8)         /* store y[i] */

    incq    %rdi
    jmp     .L_scale_remainder

.L_done_scale:

    /* ------------------------------------------------------------
     * Step 3: y += beta * (B * x)
     * ---------------------------------------------------------- */
    xorq    %rdi, %rdi                  /* i = 0 */
.L_outer_B:
    cmpq    %rbx, %rdi
    jge     .L_done_B

    vxorpd  %ymm0, %ymm0, %ymm0         /* vector accumulator */
    vxorpd  %xmm5, %xmm5, %xmm5         /* scalar remainder accumulator */

    /* row_ptr = B + i * n * 8 */
    movq    %rdi, %rax
    imulq   %rbx, %rax
    leaq    (%r13,%rax,8), %rsi         /* rsi = &B[i*n] */

    xorq    %rcx, %rcx                  /* j = 0 */
.L_inner_B:
    leaq    -4(%rbx), %rax
    cmpq    %rax, %rcx
    jg      .L_remainder_B

    vmovupd (%rsi,%rcx,8), %ymm1        /* load 4 elements of B row */
    vmovupd (%r15,%rcx,8), %ymm4        /* load 4 elements of x */
    vmulpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rcx
    jmp     .L_inner_B

.L_remainder_B:
    cmpq    %rbx, %rcx
    jge     .L_add_to_y

    vmovsd  (%rsi,%rcx,8), %xmm1
    vmovsd  (%r15,%rcx,8), %xmm4
    vmulsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm5, %xmm5

    incq    %rcx
    jmp     .L_remainder_B

.L_add_to_y:
    /* Horizontal sum of ymm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    /* Add scalar remainder */
    vaddsd  %xmm5, %xmm0, %xmm0
    /* Multiply by beta */
    vmulsd  %xmm3, %xmm0, %xmm0         /* xmm3 = low 64 of ymm3 (beta) */
    /* Load current y[i], add, store */
    vmovsd  (%r9,%rdi,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rdi,8)

    incq    %rdi
    jmp     .L_outer_B

.L_done_B:

    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv
