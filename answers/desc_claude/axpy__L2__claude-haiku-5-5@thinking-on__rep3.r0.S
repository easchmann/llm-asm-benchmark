/* axpy: y[i] = a * x[i] + y[i] for i in [0, n)
 *
 * void axpy(long n, double a, const double *x, double *y)
 *
 * System V AMD64 ABI:
 *   %rdi = n, %xmm0 = a, %rsi = x, %rdx = y
 *
 * Uses AVX (VEX-encoded), no FMA, no AVX-512, no calls.
 * Multiply and add are separate, so each element is rounded the same
 * way as the C expression a*x[i] + y[i].
 */

        .text
        .globl  axpy
        .type   axpy, @function

axpy:
        testq   %rdi, %rdi
        jle     .Ldone                  # n <= 0: nothing to do

        vbroadcastsd %xmm0, %ymm0       # ymm0 = {a, a, a, a}

        movq    %rdi, %rcx
        andq    $-8, %rcx               # rcx = n rounded down to multiple of 8
        xorq    %rax, %rax              # i = 0
        cmpq    %rcx, %rax
        jae     .Ltail4

        # Main loop: 8 elements per iteration (two ymm registers)
.Lloop8:
        vmovupd     (%rsi,%rax,8), %ymm1
        vmovupd   32(%rsi,%rax,8), %ymm2
        vmulpd      %ymm0, %ymm1, %ymm1
        vmulpd      %ymm0, %ymm2, %ymm2
        vaddpd      (%rdx,%rax,8), %ymm1, %ymm1
        vaddpd    32(%rdx,%rax,8), %ymm2, %ymm2
        vmovupd     %ymm1, (%rdx,%rax,8)
        vmovupd     %ymm2, 32(%rdx,%rax,8)
        addq        $8, %rax
        cmpq        %rcx, %rax
        jb          .Lloop8

.Ltail4:
        # At most one 4-element vector remains
        movq    %rdi, %rcx
        subq    %rax, %rcx              # remaining = n - i
        cmpq    $4, %rcx
        jb      .Ltail1
        vmovupd     (%rsi,%rax,8), %ymm1
        vmulpd      %ymm0, %ymm1, %ymm1
        vaddpd      (%rdx,%rax,8), %ymm1, %ymm1
        vmovupd     %ymm1, (%rdx,%rax,8)
        addq        $4, %rax

.Ltail1:
        # Scalar remainder (0..3 elements)
        cmpq    %rdi, %rax
        jae     .Ldone_vz
.Lscalar:
        vmovsd      (%rsi,%rax,8), %xmm1
        vmulsd      %xmm0, %xmm1, %xmm1
        vaddsd      (%rdx,%rax,8), %xmm1, %xmm1
        vmovsd      %xmm1, (%rdx,%rax,8)
        incq        %rax
        cmpq        %rdi, %rax
        jb          .Lscalar

.Ldone_vz:
        vzeroupper                      # avoid AVX/SSE transition penalties
.Ldone:
        ret

        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
