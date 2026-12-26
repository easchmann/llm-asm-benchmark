# void axpy(long n, double a, const double *x, double *y)
# y[i] = a * x[i] + y[i], for i in [0, n)
#
# System V AMD64: n -> rdi, a -> xmm0, x -> rsi, y -> rdx

        .text
        .globl  axpy
        .type   axpy, @function
axpy:
        # Broadcast the scalar a to all four lanes of ymm0.
        # The low lane still holds a, so xmm0 can be reused for the scalar tail.
        vmovddup %ymm0, %ymm0

        # Vector length: n rounded down to a multiple of 4.
        mov     %rdi, %rax
        and     $-4, %rax

        xor     %ecx, %ecx              # i = 0

.Lvector:                               # 4-wide AVX loop, top-tested
        cmp     %rax, %rcx
        jae     .Lscalar
        vmovupd (%rsi,%rcx,8), %ymm1    # x[i..i+3]
        vmulpd  %ymm0, %ymm1, %ymm1     # a * x[i..i+3]
        vmovupd (%rdx,%rcx,8), %ymm2    # y[i..i+3]
        vaddpd  %ymm2, %ymm1, %ymm1     # a*x + y
        vmovupd %ymm1, (%rdx,%rcx,8)
        add     $4, %rcx
        jmp     .Lvector

.Lscalar:                               # scalar loop for n mod 4 tail
        cmp     %rdi, %rcx
        jae     .Ldone
        vmovsd  (%rsi,%rcx,8), %xmm1    # x[i]
        vmulsd  %xmm0, %xmm1, %xmm1     # a * x[i]
        vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1  # + y[i]
        vmovsd  %xmm1, (%rdx,%rcx,8)
        inc     %rcx
        jmp     .Lscalar

.Ldone:
        vzeroupper
        ret
        .size   axpy, .-axpy
