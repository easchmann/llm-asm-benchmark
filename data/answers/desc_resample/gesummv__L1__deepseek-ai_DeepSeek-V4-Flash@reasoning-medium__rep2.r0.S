/* gesummv: perform matrix-vector multiply for A and B, then combine with alpha and beta.
   void gesummv(long n, double alpha, double beta,
                const double *A, const double *B,
                double *tmp, const double *x, double *y) */

    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    /* Prologue: save callee-saved registers and set up frame */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments to callee-saved registers */
    movq    %rdi, %r12          /* n */
    movq    %rdx, %r13          /* A */
    movq    %rcx, %r14          /* B */
    movq    %r8,  %rbx          /* tmp */
    movq    %r9,  %r15          /* x */
    movq    16(%rbp), %r9       /* y (8th argument, on stack) */

    /* Keep alpha and beta in XMM8, XMM9 for later use */
    vmovapd %xmm0, %xmm8
    vmovapd %xmm1, %xmm9

    /* Compute n_aligned = n & ~3 (largest multiple of 4 <= n) */
    movq    %r12, %r10
    andq    $-4, %r10

    /* Compute row stride in bytes: n * 8 */
    movq    %r12, %r8
    shlq    $3, %r8

    /* Initialize row pointers */
    movq    %r13, %rdx          /* current A row */
    movq    %r14, %rcx          /* current B row */
    xorl    %edi, %edi          /* i = 0 */

.L_row_loop:
    cmpq    %r12, %rdi          /* if (i >= n) done */
    jge     .L_done

    /* Zero vector accumulators */
    vxorpd  %ymm0, %ymm0, %ymm0  /* sa accumulator */
    vxorpd  %ymm1, %ymm1, %ymm1  /* sb accumulator */

    /* j = 0 */
    xorl    %r11d, %r11d

    /* Vector loop for multiples of 4 */
    testq   %r10, %r10
    jz      .L_after_vector     /* if n_aligned == 0, skip */

.L_vector_loop:
    cmpq    %r10, %r11
    jge     .L_after_vector

    /* Load A[j..j+3], B[j..j+3], x[j..j+3] */
    vmovupd (%rdx,%r11,8), %ymm2
    vmovupd (%rcx,%r11,8), %ymm3
    vmovupd (%r15,%r11,8), %ymm4

    /* A * x, B * x */
    vmulpd  %ymm4, %ymm2, %ymm2
    vmulpd  %ymm4, %ymm3, %ymm3

    /* Accumulate */
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1

    addq    $4, %r11
    jmp     .L_vector_loop

.L_after_vector:
    /* Reduce 4-lane vectors to scalars in XMM0, XMM1 */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    /* Handle remaining elements (n % 4) scalar */
    cmpq    %r12, %r11
    jge     .L_store

.L_scalar_loop:
    movsd   (%rdx,%r11,8), %xmm2
    movsd   (%rcx,%r11,8), %xmm3
    movsd   (%r15,%r11,8), %xmm4
    mulsd   %xmm4, %xmm2        /* A*x */
    mulsd   %xmm4, %xmm3        /* B*x */
    addsd   %xmm2, %xmm0        /* sa += */
    addsd   %xmm3, %xmm1        /* sb += */
    incq    %r11
    cmpq    %r12, %r11
    jl      .L_scalar_loop

.L_store:
    /* Store tmp[i] = sa */
    movsd   %xmm0, (%rbx)

    /* Compute y[i] = alpha * sa + beta * sb */
    mulsd   %xmm8, %xmm0        /* alpha * sa */
    mulsd   %xmm9, %xmm1        /* beta * sb */
    addsd   %xmm1, %xmm0        /* sum */
    movsd   %xmm0, (%r9)        /* y[i] */

    /* Advance pointers to next row/element */
    addq    %r8, %rdx           /* A row += n_bytes */
    addq    %r8, %rcx           /* B row += n_bytes */
    addq    $8, %rbx            /* tmp++ */
    addq    $8, %r9             /* y++ */
    incq    %rdi                /* i++ */
    jmp     .L_row_loop

.L_done:
    /* Epilogue: restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
