        .text
        .globl axpy
        .type axpy, @function

# void axpy(long n, double a, const double *x, double *y)
# n   -> %rdi
# a   -> %xmm0
# x   -> %rsi
# y   -> %rdx
axpy:
        vbroadcastsd %xmm0, %ymm0      # broadcast a to all 4 lanes

        xorq    %rcx, %rcx             # rcx = index
        movq    %rdi, %r8
        andq    $-4, %r8               # r8 = n rounded down to multiple of 4

.Lvec_loop:
        cmpq    %r8, %rcx
        jge     .Lscalar

        vmovupd (%rsi,%rcx,8), %ymm1   # x[rcx:rcx+4]
        vmovupd (%rdx,%rcx,8), %ymm2   # y[rcx:rcx+4]
        vmulpd  %ymm0, %ymm1, %ymm1    # x * a
        vaddpd  %ymm2, %ymm1, %ymm1    # + y
        vmovupd %ymm1, (%rdx,%rcx,8)

        addq    $4, %rcx
        jmp     .Lvec_loop

.Lscalar:
        cmpq    %rdi, %rcx
        jge     .Ldone

        vmovsd  (%rsi,%rcx,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  (%rdx,%rcx,8), %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdx,%rcx,8)

        incq    %rcx
        jmp     .Lscalar

.Ldone:
        vzeroupper
        ret

        .size axpy, .-axpy
