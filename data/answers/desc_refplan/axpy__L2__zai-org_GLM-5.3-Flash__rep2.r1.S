# void axpy(long n, double a, const double *x, double *y)
# y[i] = a * x[i] + y[i], for i in [0, n)
#
# Fix over previous attempt: the broadcast was wrong. A plain
# "vmovddup %ymm0, %ymm0" on a register whose upper lanes are 0/undefined
# duplicates *lane 0* into lane 1, but lanes 2 and 3 come from the upper
# 128-bit half, which is 0.0 -- so elements 2 and 3 of every 4-vector were
# multiplied by 0 instead of a. The broadcast is now built correctly:
# duplicate the scalar into both halves of the low 128 bits first
# (vmovddup on xmm), then copy that 128-bit half into the upper half
# with vinsertf128.
#
# System V AMD64: n -> rdi, a -> xmm0, x -> rsi, y -> rdx

        .text
        .globl  axpy
        .type   axpy, @function
axpy:
        # Broadcast a to all four lanes of ymm0.
        vmovddup    %xmm0, %xmm0            # xmm0 = [a, a]
        vinsertf128 $1, %xmm0, %ymm0, %ymm0 # ymm0 = [a, a, a, a]

        # Vector length: n rounded down to a multiple of 4.
        mov     %rdi, %rax
        and     $-4, %rax                 # rax = n & ~3 (end of vector part)

        xor     %ecx, %ecx                # i = 0

.Lvector:                               # 4-wide AVX loop, top-tested
        cmp     %rax, %rcx
        jae     .Lscalar
        vmovupd (%rsi,%rcx,8), %ymm1      # x[i..i+3]
        vmulpd  %ymm0, %ymm1, %ymm1       # a * x[i..i+3]
        vmovupd (%rdx,%rcx,8), %ymm2      # y[i..i+3]
        vaddpd  %ymm2, %ymm1, %ymm1       # a*x + y
        vmovupd %ymm1, (%rdx,%rcx,8)
        add     $4, %rcx
        jmp     .Lvector

.Lscalar:                               # scalar loop for n mod 4 tail
        cmp     %rdi, %rcx
        jae     .Ldone
        vmovsd  (%rsi,%rcx,8), %xmm1      # x[i]
        vmulsd  %xmm0, %xmm1, %xmm1       # a * x[i]
        vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1   # + y[i]
        vmovsd  %xmm1, (%rdx,%rcx,8)
        inc     %rcx
        jmp     .Lscalar

.Ldone:
        vzeroupper
        ret
        .size   axpy, .-axpy
