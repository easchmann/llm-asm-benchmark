/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * System V AMD64 ABI:
 *   n = rdi, alpha = xmm0, beta = xmm1
 *   A = rsi, B = rdx, tmp = rcx, x = r8, y = r9
 *
 * For each i:
 *   tmp[i] = sum_j A[i][j] * x[j]
 *   y[i]   = sum_j B[i][j] * x[j]
 *   y[i]   = alpha * tmp[i] + beta * y[i]
 */

    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save params to stack */
    subq    $64, %rsp
    movsd   %xmm0, 0(%rsp)      /* alpha */
    movsd   %xmm1, 8(%rsp)      /* beta */
    movq    %rdi, 16(%rsp)      /* n */
    movq    %rsi, 24(%rsp)      /* A base */
    movq    %rdx, 32(%rsp)      /* B base */
    movq    %rcx, 40(%rsp)      /* tmp base */
    movq    %r8,  48(%rsp)      /* x base */
    movq    %r9,  56(%rsp)      /* y base */

    xorq    %r12, %r12          /* i = 0 */

.Louter:
    movq    16(%rsp), %rax      /* n */
    cmpq    %rax, %r12
    jge     .Ldone

    /* row byte offset = i * n * 8 */
    movq    %r12, %r13
    imulq   %rax, %r13
    shlq    $3, %r13

    movq    24(%rsp), %r14
    addq    %r13, %r14          /* &A[i][0] */

    movq    32(%rsp), %r15
    addq    %r13, %r15          /* &B[i][0] */

    movq    48(%rsp), %rbx      /* x base */

    vxorpd  %ymm0, %ymm0, %ymm0  /* accumA */
    vxorpd  %ymm1, %ymm1, %ymm1  /* accumB */

    xorq    %rdx, %rdx          /* j = 0 */

.Lvec:
    movq    16(%rsp), %rax      /* n */
    subq    %rdx, %rax
    cmpq    $4, %rax
    jl      .Lvec_end

    vmovupd (%r14,%rdx,8), %ymm2
    vmovupd (%rbx,%rdx,8), %ymm4
    vmulpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vmovupd (%r15,%rdx,8), %ymm3
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    addq    $4, %rdx
    jmp     .Lvec

.Lvec_end:
    /* Reduce ymm0 -> scalar sumA */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   /* xmm0[0] = sumA */

    /* Reduce ymm1 -> scalar sumB */
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1   /* xmm1[0] = sumB */

    vmovapd %xmm0, %xmm5          /* sumA */
    vmovapd %xmm1, %xmm6          /* sumB */

.Lscalar:
    movq    16(%rsp), %rax
    cmpq    %rax, %rdx
    jge     .Lscalar_done

    movsd   (%r14,%rdx,8), %xmm2
    mulsd   (%rbx,%rdx,8), %xmm2
    addsd   %xmm2, %xmm5

    movsd   (%r15,%rdx,8), %xmm2
    mulsd   (%rbx,%rdx,8), %xmm2
    addsd   %xmm2, %xmm6

    incq    %rdx
    jmp     .Lscalar

.Lscalar_done:
    /* Element byte offset = i * 8 */
    movq    %r12, %rax
    shlq    $3, %rax

    /* tmp[i] = sumA */
    movq    40(%rsp), %r10
    movsd   %xmm5, (%r10,%rax)

    /* y[i] = alpha*sumA + beta*sumB */
    mulsd   0(%rsp), %xmm5
    mulsd   8(%rsp), %xmm6
    addsd   %xmm6, %xmm5
    movq    56(%rsp), %r11
    movsd   %xmm5, (%r11,%rax)

    incq    %r12
    jmp     .Louter

.Ldone:
    vzeroupper
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
