    .text
    .globl  gesummv
    .type   gesummv, @function

/* void gesummv(long n, double alpha, double beta,
                const double *A, const double *B,
                double *tmp, const double *x, double *y) */
gesummv:
    /* Prologue: save callee-saved registers */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Preserve alpha and beta in caller-saved vector registers */
    vmovapd %xmm0, %xmm12          /* alpha */
    vmovapd %xmm1, %xmm13          /* beta  */

    /* Move arguments into regs we can use freely */
    movq    %rdi, %r10             /* n */
    movq    %rdx, %r12             /* A row pointer (will be advanced) */
    movq    %rcx, %r13             /* B row pointer (will be advanced) */
    movq    %r9,  %r15             /* x */
    movq    16(%rbp), %r14         /* y (stack argument) */

    /* i = 0 */
    xorl    %r11d, %r11d

.Lrow_loop:
    cmpq    %r10, %r11             /* if i >= n, done */
    jge     .Ldone

    /* Zero vector accumulators for A and B dot products */
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    /* j = 0 */
    xorl    %ebx, %ebx

.Lcol_loop:
    leaq    4(%rbx), %rax
    cmpq    %r10, %rax             /* if j+4 > n, scalar tail */
    jg      .Ltail_start

    /* Load x[j..j+3] */
    vmovupd (%r15,%rbx,8), %ymm4
    /* Load A[i][j..j+3] */
    vmovupd (%r12,%rbx,8), %ymm5
    /* Load B[i][j..j+3] */
    vmovupd (%r13,%rbx,8), %ymm6

    /* A*x and accumulate */
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    /* B*x and accumulate */
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3

    addq    $4, %rbx
    jmp     .Lcol_loop

.Ltail_start:
    /* Reduce vector accumulators to scalars */
    vextractf128 $1, %ymm2, %xmm8
    vaddpd  %xmm8, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vmovapd %xmm2, %xmm6           /* sumA */

    vextractf128 $1, %ymm3, %xmm9
    vaddpd  %xmm9, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vmovapd %xmm3, %xmm7           /* sumB */

    /* Scalar remainder (j .. n-1) */
    cmpq    %r10, %rbx
    jge     .Ltail_done

.Ltail_loop:
    vmovsd  (%r15,%rbx,8), %xmm0   /* x[j] */
    vmovsd  (%r12,%rbx,8), %xmm1   /* A[i][j] */
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm6, %xmm6

    vmovsd  (%r13,%rbx,8), %xmm1   /* B[i][j] */
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm7, %xmm7

    incq    %rbx
    cmpq    %r10, %rbx
    jl      .Ltail_loop

.Ltail_done:
    /* y[i] = alpha * sumA + beta * sumB */
    vmulsd  %xmm12, %xmm6, %xmm0   /* alpha * sumA */
    vmulsd  %xmm13, %xmm7, %xmm1   /* beta  * sumB */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%r11,8)   /* store y[i] */

    /* Advance A and B row pointers by n elements (8*n bytes) */
    movq    %r10, %rax
    shlq    $3, %rax
    addq    %rax, %r12
    addq    %rax, %r13

    incq    %r11
    jmp     .Lrow_loop

.Ldone:
    /* Epilogue: restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   gesummv, .-gesummv
