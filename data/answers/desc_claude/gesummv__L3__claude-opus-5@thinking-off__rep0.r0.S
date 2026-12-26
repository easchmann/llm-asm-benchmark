    .text
    .globl gesummv
    .type gesummv, @function

/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B, double *tmp,
 *              const double *x, double *y)
 *
 * rdi = n, xmm0 = alpha, xmm1 = beta,
 * rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 *
 * y[i] = alpha * sum_j A[i][j]*x[j] + beta * sum_j B[i][j]*x[j]
 */
gesummv:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14

    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd    %xmm0, %ymm14          /* alpha (low lane used) */
    vbroadcastsd    %xmm1, %ymm15          /* beta  (low lane used) */

    movq    %rdi, %r10                     /* n */
    movq    %rsi, %r11                     /* A row ptr */
    movq    %rdx, %rbx                     /* B row ptr */
    xorq    %r12, %r12                     /* i = 0 */

    movq    %r10, %r13
    andq    $-4, %r13
    shlq    $3, %r13                       /* bytes covered by 4-wide loop */

    movq    %r10, %r14
    shlq    $3, %r14                       /* row size in bytes = n*8 */

    movq    %r10, %rbp
    andq    $-8, %rbp
    shlq    $3, %rbp                       /* bytes covered by 8-wide loop */

.Lrow_loop:
    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5
    vxorpd  %xmm6, %xmm6, %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7
    vxorpd  %xmm10, %xmm10, %xmm10
    vxorpd  %xmm11, %xmm11, %xmm11

    xorq    %rax, %rax                     /* byte offset into row / x */

    testq   %rbp, %rbp
    je      .Lv4_check

.Lv8_loop:
    vmovupd (%r8,%rax), %ymm0
    vmovupd 32(%r8,%rax), %ymm1
    vmovupd (%r11,%rax), %ymm2
    vmovupd 32(%r11,%rax), %ymm3
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm6, %ymm6
    vmovupd (%rbx,%rax), %ymm2
    vmovupd 32(%rbx,%rax), %ymm3
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm5, %ymm5
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm7, %ymm7
    addq    $64, %rax
    cmpq    %rbp, %rax
    jb      .Lv8_loop

.Lv4_check:
    vaddpd  %ymm6, %ymm4, %ymm4
    vaddpd  %ymm7, %ymm5, %ymm5

    cmpq    %r13, %rax
    jae     .Lscalar_check

.Lv4_loop:
    vmovupd (%r8,%rax), %ymm0
    vmovupd (%r11,%rax), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd (%rbx,%rax), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm5, %ymm5
    addq    $32, %rax
    cmpq    %r13, %rax
    jb      .Lv4_loop

.Lscalar_check:
    cmpq    %r14, %rax
    jae     .Lreduce

.Lscalar_loop:
    vmovsd  (%r8,%rax), %xmm0
    vmovsd  (%r11,%rax), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm10, %xmm10
    vmovsd  (%rbx,%rax), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm11, %xmm11
    addq    $8, %rax
    cmpq    %r14, %rax
    jb      .Lscalar_loop

.Lreduce:
    vextractf128 $1, %ymm4, %xmm2
    vaddpd  %xmm2, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm10, %xmm4, %xmm4

    vextractf128 $1, %ymm5, %xmm3
    vaddpd  %xmm3, %xmm5, %xmm5
    vunpckhpd %xmm5, %xmm5, %xmm3
    vaddsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm11, %xmm5, %xmm5

    vmulsd  %xmm14, %xmm4, %xmm4
    vmulsd  %xmm15, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9,%r12,8)

    addq    %r14, %r11
    addq    %r14, %rbx
    incq    %r12
    cmpq    %r10, %r12
    jb      .Lrow_loop

    vzeroupper
.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size gesummv, .-gesummv
