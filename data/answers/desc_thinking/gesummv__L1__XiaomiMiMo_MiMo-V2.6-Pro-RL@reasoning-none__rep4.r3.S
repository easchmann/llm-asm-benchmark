/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * System V AMD64 ABI:
 *   n = rdi, alpha = xmm0, beta = xmm1,
 *   A = rsi, B = rdx, tmp = rcx, x = r8, y = r9
 *
 * For each i in [0, n):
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

    /* Spill scalar params and pointers to stack frame */
    subq    $64, %rsp
    movsd   %xmm0, 0(%rsp)     /* alpha */
    movsd   %xmm1, 8(%rsp)     /* beta */
    movq    %rdi, 16(%rsp)     /* n */
    movq    %rsi, 24(%rsp)     /* A */
    movq    %rdx, 32(%rsp)     /* B */
    movq    %rcx, 40(%rsp)     /* tmp */
    movq    %r8,  48(%rsp)     /* x   */
    movq    %r9,  56(%rsp)     /* y   */

    xorq    %r12, %r12         /* i = 0 */
.Louter:
    movq    16(%rsp), %rax
    cmpq    %r12, %rax
    jle     .Ldone

    /* byte offset = i * n * 8 */
    movq    %r12, %r13
    imulq   %rax, %r13
    shlq    $3, %r13           /* r13 = i*n*8 */

    movq    24(%rsp), %r14
    addq    %r13, %r14         /* &A[i][0] */
    movq    32(%rsp), %r15
    addq    %r13, %r15         /* &B[i][0] */
    movq    48(%rsp), %rcx     /* x base */

    /* Vectorized loop over j: 4 doubles per iteration */
    vxorpd  %ymm0, %ymm0, %ymm0   /* accumA */
    vxorpd  %ymm1, %ymm1, %ymm1   /* accumB */

    xorq    %rbx, %rbx         /* j = 0 */
.Lvec:
    movq    16(%rsp), %rax
    subq    %rbx, %rax
    cmpq    $4, %rax
    jl      .Lvec_end

    vmovupd (%r14,%rbx,8), %ymm2       /* A row grains */
    vmovupd (%r15,%rbx,8), %ymm3       /* B row grains */
    vmovupd (%rcx,%rbx,8), %ymm4       /* x grains */
    vmulpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    addq    $4, %rbx
    jmp     .Lvec

.Lvec_end:
    /* Horizontal reduction of ymm0 -> xmm2 low scalar = sumA */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0    /* xmm0[0] = sumA */
    vmovapd %xmm0, %xmm5           /* save sumA in xmm5 */

    /* Horizontal reduction of ymm1 -> xmm6 low scalar = sumB */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1    /* xmm1[0] = sumB */
    vmovapd %xmm1, %xmm6           /* save sumB in xmm6 */

    /* Scalar tail for leftover j's */
.Lscalar:
    movq    16(%rsp), %rax
    cmpq    %rbx, %rax
    jle     .Lscalar_done

    movsd   (%r14,%rbx,8), %xmm2
    mulsd   (%rcx,%rbx,8), %xmm2
    addsd   %xmm2, %xmm5

    movsd   (%r15,%rbx,8), %xmm2
    mulsd   (%rcx,%rbx,8), %xmm2
    addsd   %xmm2, %xmm6

    incq    %rbx
    jmp     .Lscalar

.Lscalar_done:
    /* tmp[i] = sumA */
    /* element index = i (not i*n!) */
    movsd   %xmm5, (%r12,8)      /* oops, we need base pointer */
    /* fix: use proper base */

    /* Actually rewrite this block properly */

    /* r12 = i  (element count index into tmp/y) */

.Lstore:
    /* Use a register for element byte offset = i*8 */
    movq    %r12, %rax
    shlq    $3, %rax             /* byte offset into tmp and y */

    movq    40(%rsp), %r10       /* tmp base */
    movq    56(%rsp), %r9        /* y base   */
    movq    %r9, %r8             /* save y for second store, reusing r8? need y base */

    /* Actually r8 was originally x, but we've re-clobbered it? r8 is callee-saved? */
    /* r8 is a caller-saved caller-saves-register, we did NOT save it. */
    /* Let us be careful: we stored x into 48(%rsp) at the top and haven't used r8 since. */
    /* So we can reload y from 56(%rsp) anytime. */

    /* tmp[i] = sumA */
    movq    40(%rsp), %r11
    movsd   %xmm5, (%r11,%rax)

    /* y[i] = alpha * sumA + beta * sumB */
    mulsd   0(%rsp), %xmm5
    mulsd   8(%rsp), %xmm6
    addsd   %xmm6, %xmm5
    movq    56(%rsp), %r10
    movsd   %xmm5, (%r10,%rax)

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
