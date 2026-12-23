# void axpy(long n, double a, const double *x, double *y)
# System V: n -> %rdi, a -> %xmm0, x -> %rsi, y -> %rdx
# Computes y[i] = a * x[i] + y[i] for i in [0, n)

        .text
        .globl  axpy
        .type   axpy, @function
        .p2align 4
axpy:
        vbroadcastsd %xmm0, %ymm0          # ymm0 = {a, a, a, a}
        xorq    %rax, %rax                  # i = 0

        # ---- main loop: 8 doubles per iteration ----
        movq    %rdi, %rcx
        andq    $-8, %rcx                   # rcx = n rounded down to multiple of 8
        testq   %rcx, %rcx
        jz      .Lblock4
        .p2align 4
.Lloop8:
        vmulpd  (%rsi,%rax,8), %ymm0, %ymm1
        vmulpd  32(%rsi,%rax,8), %ymm0, %ymm2
        vaddpd  (%rdx,%rax,8), %ymm1, %ymm1
        vaddpd  32(%rdx,%rax,8), %ymm2, %ymm2
        vmovupd %ymm1, (%rdx,%rax,8)
        vmovupd %ymm2, 32(%rdx,%rax,8)
        addq    $8, %rax
        cmpq    %rcx, %rax
        jb      .Lloop8

        # ---- one block of 4 if available ----
.Lblock4:
        movq    %rdi, %rcx
        andq    $-4, %rcx
        cmpq    %rcx, %rax
        jae     .Lscalar
        vmulpd  (%rsi,%rax,8), %ymm0, %ymm1
        vaddpd  (%rdx,%rax,8), %ymm1, %ymm1
        vmovupd %ymm1, (%rdx,%rax,8)
        addq    $4, %rax

        # ---- scalar remainder (0..3 elements) ----
.Lscalar:
        cmpq    %rdi, %rax
        jae     .Ldone
.Lloop1:
        vmulsd  (%rsi,%rax,8), %xmm0, %xmm1
        vaddsd  (%rdx,%rax,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdx,%rax,8)
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Lloop1

.Ldone:
        vzeroupper
        ret
        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
