/* call-id: 804491 */
/* void axpy(long n, double a, const double *x, double *y)
 *   rdi = n, xmm0 = a, rsi = x, rdx = y
 *   y[i] = a * x[i] + y[i]
 */

        .text
        .globl  axpy
        .type   axpy, @function
        .p2align 4
axpy:
        testq   %rdi, %rdi
        jle     .Ldone

        /* broadcast scalar a into all lanes of ymm0 */
        vbroadcastsd %xmm0, %ymm0

        xorq    %rax, %rax              /* i = 0 */

        /* ---- main loop: 16 doubles per iteration ---- */
        movq    %rdi, %r8
        andq    $-16, %r8               /* r8 = n & ~15 */
        jz      .Ltail4_setup

        .p2align 4
.Lloop16:
        vmovupd (%rsi,%rax,8), %ymm1
        vmovupd 32(%rsi,%rax,8), %ymm2
        vmovupd 64(%rsi,%rax,8), %ymm3
        vmovupd 96(%rsi,%rax,8), %ymm4

        vmulpd  %ymm0, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm2, %ymm2
        vmulpd  %ymm0, %ymm3, %ymm3
        vmulpd  %ymm0, %ymm4, %ymm4

        vaddpd  (%rdx,%rax,8), %ymm1, %ymm1
        vaddpd  32(%rdx,%rax,8), %ymm2, %ymm2
        vaddpd  64(%rdx,%rax,8), %ymm3, %ymm3
        vaddpd  96(%rdx,%rax,8), %ymm4, %ymm4

        vmovupd %ymm1, (%rdx,%rax,8)
        vmovupd %ymm2, 32(%rdx,%rax,8)
        vmovupd %ymm3, 64(%rdx,%rax,8)
        vmovupd %ymm4, 96(%rdx,%rax,8)

        addq    $16, %rax
        cmpq    %r8, %rax
        jb      .Lloop16

.Ltail4_setup:
        /* ---- tail loop: 4 doubles per iteration ---- */
        movq    %rdi, %r8
        andq    $-4, %r8                /* r8 = n & ~3 */
        cmpq    %r8, %rax
        jae     .Ltail1_setup

        .p2align 4
.Lloop4:
        vmovupd (%rsi,%rax,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  (%rdx,%rax,8), %ymm1, %ymm1
        vmovupd %ymm1, (%rdx,%rax,8)
        addq    $4, %rax
        cmpq    %r8, %rax
        jb      .Lloop4

.Ltail1_setup:
        /* ---- scalar remainder ---- */
        cmpq    %rdi, %rax
        jae     .Lout

        .p2align 4
.Lloop1:
        vmovsd  (%rsi,%rax,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%rdx,%rax,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdx,%rax,8)
        addq    $1, %rax
        cmpq    %rdi, %rax
        jb      .Lloop1

.Lout:
        vzeroupper
.Ldone:
        ret
        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
