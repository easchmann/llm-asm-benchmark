    .text
    .globl  mvt
    .type   mvt, @function

/* void mvt(long n, double *x1, double *x2,
            const double *y_1, const double *y_2, const double *A)
   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A        */

mvt:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13

    movq    %rdi, %rbx              /* n */
    movq    %r9,  %r12              /* A row pointer, advances by n*8 */
    leaq    0(,%rbx,8), %r13        /* row stride in bytes */
    xorq    %rbp, %rbp              /* i = 0 */

    /* precompute vector loop trip bounds */
    movq    %rbx, %r10
    andq    $-16, %r10              /* n16 = n & ~15 : count for 16-wide body */
    leaq    0(,%r10,8), %r10        /* byte offset where 16-wide body ends */
    movq    %rbx, %r11
    andq    $-4, %r11
    leaq    0(,%r11,8), %r11        /* byte offset where 4-wide body ends */

.Lrow:
    /* y2i = y_2[i], broadcast */
    vbroadcastsd (%r8,%rbp,8), %ymm15

    vxorpd  %ymm0, %ymm0, %ymm0     /* acc0 */
    vxorpd  %ymm1, %ymm1, %ymm1     /* acc1 */
    vxorpd  %ymm2, %ymm2, %ymm2     /* acc2 */
    vxorpd  %ymm3, %ymm3, %ymm3     /* acc3 */

    xorq    %rax, %rax              /* byte offset j*8 */

    /* ---- main body: 16 doubles per iteration ---- */
    cmpq    %r10, %rax
    jae     .Ltail4
.Lb16:
    vmovupd 0(%r12,%rax), %ymm4
    vmovupd 32(%r12,%rax), %ymm5
    vmovupd 64(%r12,%rax), %ymm6
    vmovupd 96(%r12,%rax), %ymm7

    /* x1[i] += sum A[i][j]*y_1[j] */
    vmovupd 0(%rcx,%rax), %ymm8
    vmovupd 32(%rcx,%rax), %ymm9
    vmovupd 64(%rcx,%rax), %ymm10
    vmovupd 96(%rcx,%rax), %ymm11
    vmulpd  %ymm8,  %ymm4, %ymm8
    vmulpd  %ymm9,  %ymm5, %ymm9
    vmulpd  %ymm10, %ymm6, %ymm10
    vmulpd  %ymm11, %ymm7, %ymm11
    vaddpd  %ymm8,  %ymm0, %ymm0
    vaddpd  %ymm9,  %ymm1, %ymm1
    vaddpd  %ymm10, %ymm2, %ymm2
    vaddpd  %ymm11, %ymm3, %ymm3

    /* x2[j] += A[i][j]*y_2[i] */
    vmovupd 0(%rdx,%rax), %ymm12
    vmovupd 32(%rdx,%rax), %ymm13
    vmulpd  %ymm15, %ymm4, %ymm4
    vmulpd  %ymm15, %ymm5, %ymm5
    vaddpd  %ymm4,  %ymm12, %ymm12
    vaddpd  %ymm5,  %ymm13, %ymm13
    vmovupd %ymm12, 0(%rdx,%rax)
    vmovupd %ymm13, 32(%rdx,%rax)

    vmovupd 64(%rdx,%rax), %ymm12
    vmovupd 96(%rdx,%rax), %ymm13
    vmulpd  %ymm15, %ymm6, %ymm6
    vmulpd  %ymm15, %ymm7, %ymm7
    vaddpd  %ymm6,  %ymm12, %ymm12
    vaddpd  %ymm7,  %ymm13, %ymm13
    vmovupd %ymm12, 64(%rdx,%rax)
    vmovupd %ymm13, 96(%rdx,%rax)

    addq    $128, %rax
    cmpq    %r10, %rax
    jb      .Lb16

.Ltail4:
    /* ---- 4 doubles per iteration ---- */
    cmpq    %r11, %rax
    jae     .Lreduce
.Lb4:
    vmovupd 0(%r12,%rax), %ymm4
    vmovupd 0(%rcx,%rax), %ymm8
    vmulpd  %ymm8, %ymm4, %ymm8
    vaddpd  %ymm8, %ymm0, %ymm0

    vmovupd 0(%rdx,%rax), %ymm12
    vmulpd  %ymm15, %ymm4, %ymm4
    vaddpd  %ymm4,  %ymm12, %ymm12
    vmovupd %ymm12, 0(%rdx,%rax)

    addq    $32, %rax
    cmpq    %r11, %rax
    jb      .Lb4

.Lreduce:
    /* horizontal sum of ymm0..ymm3 into xmm0 (scalar) */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    /* ---- scalar remainder: j from rax/8 to n-1 ---- */
    movq    %rbx, %r9
    shlq    $3, %r9                 /* n*8 */
    cmpq    %r9, %rax
    jae     .Lstore
.Lb1:
    vmovsd  0(%r12,%rax), %xmm4
    vmovsd  0(%rcx,%rax), %xmm8
    vmulsd  %xmm8, %xmm4, %xmm8
    vaddsd  %xmm8, %xmm0, %xmm0

    vmovsd  0(%rdx,%rax), %xmm12
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  %xmm4,  %xmm12, %xmm12
    vmovsd  %xmm12, 0(%rdx,%rax)

    addq    $8, %rax
    cmpq    %r9, %rax
    jb      .Lb1

.Lstore:
    vaddsd  (%rsi,%rbp,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rbp,8)

    addq    %r13, %r12              /* A += n*8 */
    incq    %rbp
    cmpq    %rbx, %rbp
    jb      .Lrow

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Ldone:
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
