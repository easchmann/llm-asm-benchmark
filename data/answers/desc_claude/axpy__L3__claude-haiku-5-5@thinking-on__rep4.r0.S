# axpy: y[i] += a * x[i] for i in [0, n)
# void axpy(long n, double a, const double *x, double *y)
# SysV AMD64: n=%rdi, a=%xmm0, x=%rsi, y=%rdx
# Uses AVX (VEX-encoded) only. No FMA, so results match a separate mul then add.

        .text
        .globl  axpy
        .type   axpy, @function
axpy:
        testq   %rdi, %rdi
        jle     .Lret                   # n <= 0: nothing to do

        vbroadcastsd %xmm0, %ymm0       # ymm0 = {a, a, a, a}
        xorl    %eax, %eax              # i = 0
        movq    %rdi, %rcx
        andq    $-8, %rcx               # rcx = n rounded down to a multiple of 8

        # Main loop: 8 doubles per iteration
.Lloop8:
        cmpq    %rcx, %rax
        jae     .Lafter8
        vmovupd (%rsi,%rax,8), %ymm1
        vmovupd 32(%rsi,%rax,8), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1     # a * x
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  (%rdx,%rax,8), %ymm1, %ymm1    # + y
        vaddpd  32(%rdx,%rax,8), %ymm2, %ymm2
        vmovupd %ymm1, (%rdx,%rax,8)
        vmovupd %ymm2, 32(%rdx,%rax,8)
        addq    $8, %rax
        jmp     .Lloop8

        # Optional single 4-wide block
.Lafter8:
        leaq    4(%rax), %r8
        cmpq    %rdi, %r8
        ja      .Ltail                  # fewer than 4 elements remain
        vmovupd (%rsi,%rax,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  (%rdx,%rax,8), %ymm1, %ymm1
        vmovupd %ymm1, (%rdx,%rax,8)
        addq    $4, %rax

        # Scalar tail: 0 to 3 remaining elements
.Ltail:
        cmpq    %rdi, %rax
        jae     .Lexit
        vmovsd  (%rsi,%rax,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1     # low lane of ymm0/xmm0 still holds a
        vaddsd  (%rdx,%rax,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdx,%rax,8)
        incq    %rax
        jmp     .Ltail

.Lexit:
        vzeroupper                      # clear upper YMM state before returning
.Lret:
        ret
        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
