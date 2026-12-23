        .text
        .globl  gesummv
        .type   gesummv, @function

/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B, double *tmp,
 *              const double *x, double *y)
 *
 * rdi = n, xmm0 = alpha, xmm1 = beta,
 * rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 *
 * y = alpha*A*x + beta*B*x
 */
gesummv:
        testq   %rdi, %rdi
        jle     .Ldone

        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13

        /* broadcast alpha and beta into ymm14 / ymm15 */
        vbroadcastsd    %xmm0, %ymm14
        vbroadcastsd    %xmm1, %ymm15

        movq    %rsi, %r10              /* A row pointer */
        movq    %rdx, %r11              /* B row pointer */
        leaq    (,%rdi,8), %rbx         /* row stride in bytes = n*8 */
        xorq    %r12, %r12              /* i = 0 */

        /* precompute vector loop bounds */
        movq    %rdi, %r13
        andq    $-16, %r13              /* n16 = n & ~15 */
        leaq    (,%r13,8), %r13         /* byte offset of 16-aligned tail start */

.Lrow:
        vxorpd  %ymm0, %ymm0, %ymm0     /* A acc 0 */
        vxorpd  %ymm1, %ymm1, %ymm1     /* A acc 1 */
        vxorpd  %ymm2, %ymm2, %ymm2     /* A acc 2 */
        vxorpd  %ymm3, %ymm3, %ymm3     /* A acc 3 */
        vxorpd  %ymm4, %ymm4, %ymm4     /* B acc 0 */
        vxorpd  %ymm5, %ymm5, %ymm5     /* B acc 1 */
        vxorpd  %ymm6, %ymm6, %ymm6     /* B acc 2 */
        vxorpd  %ymm7, %ymm7, %ymm7     /* B acc 3 */

        xorq    %rbp, %rbp              /* byte offset j*8 */

        cmpq    $0, %r13
        je      .Lv4_init

        /* ---- main unrolled-by-16 loop ---- */
.Lv16:
        vmovupd (%r8,%rbp), %ymm8
        vmovupd 32(%r8,%rbp), %ymm9
        vmovupd 64(%r8,%rbp), %ymm10
        vmovupd 96(%r8,%rbp), %ymm11

        vmovupd (%r10,%rbp), %ymm12
        vfmadd231pd     %ymm8, %ymm12, %ymm0
        vmovupd 32(%r10,%rbp), %ymm13
        vfmadd231pd     %ymm9, %ymm13, %ymm1
        vmovupd 64(%r10,%rbp), %ymm12
        vfmadd231pd     %ymm10, %ymm12, %ymm2
        vmovupd 96(%r10,%rbp), %ymm13
        vfmadd231pd     %ymm11, %ymm13, %ymm3

        vmovupd (%r11,%rbp), %ymm12
        vfmadd231pd     %ymm8, %ymm12, %ymm4
        vmovupd 32(%r11,%rbp), %ymm13
        vfmadd231pd     %ymm9, %ymm13, %ymm5
        vmovupd 64(%r11,%rbp), %ymm12
        vfmadd231pd     %ymm10, %ymm12, %ymm6
        vmovupd 96(%r11,%rbp), %ymm13
        vfmadd231pd     %ymm11, %ymm13, %ymm7

        addq    $128, %rbp
        cmpq    %r13, %rbp
        jb      .Lv16

.Lv4_init:
        /* combine the four accumulator pairs */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4

        /* ---- remaining groups of 4 ---- */
        leaq    (,%rdi,8), %rax
        movq    %rax, %r13              /* n*8 total bytes */
        movq    %rax, %rsi
        andq    $-32, %rsi              /* bytes covered by 4-wide loop */
        cmpq    %rsi, %rbp
        jae     .Lscalar_init

.Lv4:
        vmovupd (%r8,%rbp), %ymm8
        vmovupd (%r10,%rbp), %ymm12
        vfmadd231pd     %ymm8, %ymm12, %ymm0
        vmovupd (%r11,%rbp), %ymm13
        vfmadd231pd     %ymm8, %ymm13, %ymm4
        addq    $32, %rbp
        cmpq    %rsi, %rbp
        jb      .Lv4

.Lscalar_init:
        /* horizontal reduce ymm0 -> xmm0, ymm4 -> xmm4 */
        vextractf128    $1, %ymm0, %xmm8
        vaddpd  %xmm8, %xmm0, %xmm0
        vunpckhpd       %xmm0, %xmm0, %xmm8
        vaddsd  %xmm8, %xmm0, %xmm0

        vextractf128    $1, %ymm4, %xmm9
        vaddpd  %xmm9, %xmm4, %xmm4
        vunpckhpd       %xmm4, %xmm4, %xmm9
        vaddsd  %xmm9, %xmm4, %xmm4

        cmpq    %r13, %rbp
        jae     .Lreduce

.Lscalar:
        vmovsd  (%r8,%rbp), %xmm8
        vmovsd  (%r10,%rbp), %xmm12
        vfmadd231sd     %xmm8, %xmm12, %xmm0
        vmovsd  (%r11,%rbp), %xmm13
        vfmadd231sd     %xmm8, %xmm13, %xmm4
        addq    $8, %rbp
        cmpq    %r13, %rbp
        jb      .Lscalar

.Lreduce:
        /* y[i] = alpha*dotA + beta*dotB ; tmp[i] = dotA */
        vmovsd  %xmm0, (%rcx,%r12,8)
        vmulsd  %xmm14, %xmm0, %xmm0
        vfmadd231sd     %xmm15, %xmm4, %xmm0
        vmovsd  %xmm0, (%r9,%r12,8)

        /* advance to next row */
        addq    %rbx, %r10
        addq    %rbx, %r11
        incq    %r12

        /* restore vector-loop bound (clobbered above) */
        movq    %rdi, %r13
        andq    $-16, %r13
        leaq    (,%r13,8), %r13

        cmpq    %rdi, %r12
        jb      .Lrow

        vzeroupper
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
.Ldone:
        ret

        .size   gesummv, .-gesummv
        .section        .note.GNU-stack,"",@progbits
