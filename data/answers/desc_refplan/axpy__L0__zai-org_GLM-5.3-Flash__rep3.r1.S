# void axpy(long n, double a, const double *x, double *y)
# y[i] = a * x[i] + y[i]
# System V: n = rdi, a = xmm0, x = rsi, y = rdx

        .text
        .globl  axpy
        .type   axpy, @function
axpy:
        # rax = n rounded down to a multiple of 4 (vector loop bound)
        movq    %rdi, %rax
        andq    $-4, %rax

        # broadcast a into all lanes of ymm0 (low lane still a for scalar tail)
        vbroadcastsd %xmm0, %ymm0

        # rcx = element index i
        xorl    %ecx, %ecx

        # vector loop: 4 doubles per iteration, while i < rax
.Lvec:
        cmpq    %rax, %rcx
        jae     .Lscalar
        vmovupd (%rsi,%rcx,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1
        vmovupd %ymm1, (%rdx,%rcx,8)
        addq    $4, %rcx
        jmp     .Lvec

        # scalar loop: remaining elements, while i < n
.Lscalar:
        cmpq    %rdi, %rcx
        jae     .Ldone
        vmovsd  (%rsi,%rcx,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdx,%rcx,8)
        incq    %rcx
        jmp     .Lscalar

.Ldone:
        vzeroupper
        ret
        .size   axpy, .-axpy
