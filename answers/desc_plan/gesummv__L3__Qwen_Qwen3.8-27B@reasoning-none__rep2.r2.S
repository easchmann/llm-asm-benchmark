/* x86-64 assembly implementation of gesummv */
/* void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y) */
/* System V AMD64 ABI */

    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    /* Argument mapping:
     * RDI: n
     * XMM0: alpha
     * XMM1: beta
     * RCX: A
     * R8:  B
     * R9:  tmp
     * [RSP+8]: x
     * [RSP+16]: y
     */

    /* Prologue */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    /* Load stack arguments (adjusted for 6 pushed registers = 48 bytes) */
    movq    48(%rsp), %r12    /* x pointer */
    movq    56(%rsp), %rbp    /* y pointer */

    /* Save A and B base pointers in callee-saved registers */
    movq    %rcx, %r13        /* r13 = base of A */
    movq    %r8,  %r14        /* r14 = base of B */

    /* Precompute row stride */
    movq    %rdi, %r15
    imulq   $8, %r15          /* r15 = n * 8 */

    /* Outer loop counter */
    testq   %rdi, %rdi
    je      .Lend

.Louter_loop:
    /* Pointers for current row */
    movq    %r13, %rcx        /* A row pointer */
    movq    %r14, %r8         /* B row pointer */
    movq    %r12, %rbx        /* x pointer */

    /* Initialize accumulators */
    vxorpd  %ymm2, %ymm2, %ymm2      /* acc_A = 0 */
    vxorpd  %ymm3, %ymm3, %ymm3      /* acc_B = 0 */
    vxorpd  %xmm4, %xmm4, %xmm4      /* rem_A = 0 */
    vxorpd  %xmm5, %xmm5, %xmm5      /* rem_B = 0 */

    /* Inner loop counter */
    movq    %rdi, %rdx        /* remaining elements */

    /* Vector loop (4 doubles at a time) */
    cmpq    $4, %rdx
    jb      .Linner_end_vec

.Linner_loop_vec:
    vmovupd %ymm6, 0(%rbx)    /* ymm6 = x[j..j+3] */
    vmovupd %ymm7, 0(%rcx)    /* ymm7 = A[i][j..j+3] */
    vmulpd  %ymm6, %ymm7, %ymm7  /* ymm7 = A*x */
    vaddpd  %ymm7, %ymm2, %ymm2  /* acc_A += A*x */

    vmovupd %ymm7, 0(%r8)     /* ymm7 = B[i][j..j+3] */
    vmulpd  %ymm6, %ymm7, %ymm7  /* ymm7 = B*x */
    vaddpd  %ymm7, %ymm3, %ymm3  /* acc_B += B*x */

    addq    $32, %rbx
    addq    $32, %rcx
    addq    $32, %r8
    subq    $4, %rdx
    cmpq    $4, %rdx
    jae     .Linner_loop_vec

.Linner_end_vec:
    /* Scalar remainder loop */
    testq   %rdx, %rdx
    je      .Linner_done

.Linner_loop_scalar:
    vmovsd  %xmm6, 0(%rbx)    /* xmm6 = x[j] */
    vmovsd  %xmm7, 0(%rcx)    /* xmm7 = A[i][j] */
    vmulsd  %xmm6, %xmm7, %xmm7  /* xmm7 = A*x */
    vaddsd  %xmm7, %xmm4, %xmm4  /* rem_A += A*x */

    vmovsd  %xmm7, 0(%r8)     /* xmm7 = B[i][j] */
    vmulsd  %xmm6, %xmm7, %xmm7  /* xmm7 = B*x */
    vaddsd  %xmm7, %xmm5, %xmm5  /* rem_B += B*x */

    addq    $8, %rbx
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jne     .Linner_loop_scalar

.Linner_done:
    /* Horizontal sum of acc_A (ymm2) and acc_B (ymm3) */
    /* Sum ymm2: [a0, a1, a2, a3] -> a0+a1+a2+a3 */
    vshufpd $0x66, %ymm2, %ymm6, %ymm6   /* ymm6 = [a2, a3, a0, a1] */
    vaddpd  %ymm6, %ymm2, %ymm2          /* ymm2 = [a0+a2, a1+a3, a2+a0, a3+a1] */
    vshufpd $0x4E, %ymm2, %ymm6, %ymm6   /* ymm6 = [a1+a3, a0+a2, a3+a1, a2+a0] */
    vaddpd  %ymm6, %ymm2, %ymm2          /* ymm2 = [sum, sum, sum, sum] */
    vaddsd  %xmm4, %ymm2, %ymm2          /* add remainder to lane 0 */

    /* Sum ymm3: [b0, b1, b2, b3] -> b0+b1+b2+b3 */
    vshufpd $0x66, %ymm3, %ymm6, %ymm6   /* ymm6 = [b2, b3, b0, b1] */
    vaddpd  %ymm6, %ymm3, %ymm3          /* ymm3 = [b0+b2, b1+b3, b2+b0, b3+b1] */
    vshufpd $0x4E, %ymm3, %ymm6, %ymm6   /* ymm6 = [b1+b3, b0+b2, b3+b1, b2+b0] */
    vaddpd  %ymm6, %ymm3, %ymm3          /* ymm3 = [sum, sum, sum, sum] */
    vaddsd  %xmm5, %ymm3, %ymm3          /* add remainder to lane 0 */

    /* Compute y[i] = alpha * sum_A + beta * sum_B */
    vmulsd  %xmm0, %ymm2, %ymm2          /* ymm2 lane 0 = alpha * sum_A */
    vmulsd  %xmm1, %ymm3, %ymm3          /* ymm3 lane 0 = beta * sum_B */
    vaddsd  %ymm3, %ymm2, %ymm2          /* ymm2 lane 0 = alpha*sum_A + beta*sum_B */

    /* Store result */
    vmovsd  %ymm2, 0(%rbp)

    /* Update pointers for next row */
    addq    %r15, %r13
    addq    %r15, %r14
    addq    $8, %rbp
    decq    %rdi
    jne     .Louter_loop

.Lend:
    /* Epilogue */
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
