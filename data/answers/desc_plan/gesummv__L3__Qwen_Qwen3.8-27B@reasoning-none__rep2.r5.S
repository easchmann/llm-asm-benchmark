    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    /*
     * void gesummv(long n, double alpha, double beta, 
     *              const double *A, const double *B,
     *              double *tmp, const double *x, double *y)
     *
     * Arguments (System V AMD64):
     * %rdi  : n
     * %xmm0 : alpha
     * %xmm1 : beta
     * %rcx  : A
     * %r8   : B
     * %r9   : tmp
     * 8(%rsp)  : x
     * 16(%rsp) : y
     */

    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    /* 
     * Stack frame layout:
     * RSP+0  : saved %rbp
     * RSP+8  : saved %r15
     * RSP+16 : saved %r14
     * RSP+24 : saved %r13
     * RSP+32 : saved %r12
     * RSP+40 : saved %rbx
     * RSP+48 : x (arg 7)
     * RSP+56 : y (arg 8)
     */
    
    /* Load stack arguments into callee-saved registers */
    movq    48(%rsp), %r12      /* %r12 = x */
    movq    56(%rsp), %rbp      /* %rbp = y */

    /* Save base pointers for A and B */
    movq    %rcx, %r13          /* %r13 = A_base */
    movq    %r8,  %r14          /* %r14 = B_base */

    /* Compute row stride in bytes: n * 8 */
    movq    %rdi, %r15
    shlq    $3, %r15            /* %r15 = n * 8 */

    /* Check if n == 0 (though spec says n >= 1, good practice) */
    testq   %rdi, %rdi
    je      .Lend

    /*
     * Outer loop over rows i = 0 to n-1
     * %rdi acts as the counter for remaining rows
     */
.Louter_loop:
    /* Set up pointers for the current row */
    movq    %r13, %rcx          /* %rcx = current row of A */
    movq    %r14, %r8           /* %r8  = current row of B */
    movq    %r12, %rbx          /* %rbx = x vector start */

    /* Initialize accumulators for dot products */
    vxorpd  %ymm2, %ymm2, %ymm2 /* %ymm2 = 0 (acc_A) */
    vxorpd  %ymm3, %ymm3, %ymm3 /* %ymm3 = 0 (acc_B) */
    vxorpd  %xmm4, %xmm4, %xmm4 /* %xmm4 = 0 (rem_A) */
    vxorpd  %xmm5, %xmm5, %xmm5 /* %xmm5 = 0 (rem_B) */

    /* Inner loop counter: number of elements in the row */
    movq    %rdi, %rdx          /* %rdx = n */

    /* Vectorized inner loop: process 4 doubles at a time */
    cmpq    $4, %rdx
    jb      .Linner_scalar_start

.Linner_vec:
    /* Load 4 elements from x */
    vmovupd 0(%rbx), %ymm6
    /* Load 4 elements from A row */
    vmovupd 0(%rcx), %ymm7
    /* Multiply A * x */
    vmulpd  %ymm6, %ymm7, %ymm7
    /* Accumulate */
    vaddpd  %ymm7, %ymm2, %ymm2

    /* Load 4 elements from B row */
    vmovupd 0(%r8), %ymm7
    /* Multiply B * x */
    vmulpd  %ymm6, %ymm7, %ymm7
    /* Accumulate */
    vaddpd  %ymm7, %ymm3, %ymm3

    /* Update pointers */
    addq    $32, %rbx
    addq    $32, %rcx
    addq    $32, %r8
    subq    $4, %rdx

    cmpq    $4, %rdx
    jae     .Linner_vec

.Linner_scalar_start:
    /* Scalar remainder loop: process 1 double at a time */
    testq   %rdx, %rdx
    je      .Linner_done

.Linner_scalar:
    /* Load 1 element from x */
    vmovsd  0(%rbx), %xmm6
    /* Load 1 element from A row */
    vmovsd  0(%rcx), %xmm7
    /* Multiply A * x */
    vmulsd  %xmm6, %xmm7, %xmm7
    /* Accumulate */
    vaddsd  %xmm7, %xmm4, %xmm4

    /* Load 1 element from B row */
    vmovsd  0(%r8), %xmm7
    /* Multiply B * x */
    vmulsd  %xmm6, %xmm7, %xmm7
    /* Accumulate */
    vaddsd  %xmm7, %xmm5, %xmm5

    /* Update pointers */
    addq    $8, %rbx
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx

    jne     .Linner_scalar

.Linner_done:
    /*
     * Horizontal sum of %ymm2 (acc_A) + %xmm4 (rem_A)
     * Result in %xmm2 (lane 0)
     *
     * Step 1: Swap halves and add
     * %ymm2 is [a0, a1, a2, a3]
     * vshufpd $0x66, %ymm2, %ymm6, %ymm6 -> %ymm6 = [a2, a3, a0, a1]
     * vaddpd  %ymm6, %ymm2, %ymm2 -> %ymm2 = [a0+a2, a1+a3, a0+a2, a1+a3]
     *
     * Step 2: Swap halves and add
     * vshufpd $0x4E, %ymm2, %ymm6, %ymm6 -> %ymm6 = [a1+a3, a0+a2, a1+a3, a0+a2]
     * vaddpd  %ymm6, %ymm2, %ymm2 -> %ymm2 = [sum, sum, sum, sum]
     *
     * Extract lane 0 to XMM2
     * vmovq %ymm2, %rax -> RAX = low 64 bits of YMM2 = sum_A
     * vmovq %rax, %xmm2 -> XMM2 = sum_A
     * vaddsd %xmm4, %xmm2, %xmm2 -> XMM2 = sum_A + rem_A
     */
    
    /* Horizontal sum of %ymm2 (acc_A) */
    vshufpd $0x66, %ymm2, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    vshufpd $0x4E, %ymm2, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    
    vmovq   %ymm2, %rax
    vmovq   %rax, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2

    /* Horizontal sum of %ymm3 (acc_B) */
    vshufpd $0x66, %ymm3, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3
    vshufpd $0x4E, %ymm3, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3
    
    vmovq   %ymm3, %rax
    vmovq   %rax, %xmm3
    vaddsd  %xmm5, %xmm3, %xmm3

    /*
     * Compute y[i] = alpha * sum_A + beta * sum_B
     * %xmm0 contains alpha, %xmm1 contains beta
     * %xmm2 contains sum_A + rem_A
     * %xmm3 contains sum_B + rem_B
     */
    vmulsd  %xmm0, %xmm2, %xmm2   /* %xmm2 = alpha * sum_A_total */
    vmulsd  %xmm1, %xmm3, %xmm3   /* %xmm3 = beta * sum_B_total */
    vaddsd  %xmm3, %xmm2, %xmm2   /* %xmm2 = alpha * sum_A_total + beta * sum_B_total */

    /* Store result to y[i] */
    vmovsd  %xmm2, 0(%rbp)

    /* Update pointers for next iteration */
    addq    %r15, %r13            /* Next row of A */
    addq    %r15, %r14            /* Next row of B */
    addq    $8, %rbp              /* Next element of y */
    decq    %rdi                  /* Decrement row counter */
    jne     .Louter_loop

.Lend:
    /* Epilogue: restore callee-saved registers */
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
