# void scal(long n, double a, double *x)
# x[i] = a * x[i], in place.
# System V AMD64: n in rdi, a in xmm0, x in rsi.

        .text
        .globl  scal
scal:
        # rdi = n, xmm0 = a, rsi = x
        movq    %rax, %rax              # (no-op placeholder; keep rax state irrelevant)

        # Broadcast a into ymm0 (all four lanes); low lane is still a for scalar tail.
        vbroadcastsd %xmm0, %ymm0

        # End of vector part: number of full groups of four elements.
        movq    %rdi, %rcx              # rcx = n... (scratch for index uses rax below)
        # Actually use: rax = n & -4 (count of vector elements), rcx = index i.
        movq    %rdi, %rax
        andq    $-4, %rax               # rax = n & -4, rounded down to multiple of 4
        xorl    %ecx, %ecx              # i = 0

.Lvector_loop:
        cmpq    %rax, %rcx
        jae     .Lscalar_start          # while (i < n & -4)
        vmovupd (%rsi,%rcx,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rsi,%rcx,8)
        addq    $4, %rcx
        jmp     .Lvector_loop

.Lscalar_start:
        # Scalar tail: while (i < n) x[i] *= a;
.Lscalar_loop:
        cmpq    %rdi, %rcx
        jae     .Ldone
        vmulsd  (%rsi,%rcx,8), %xmm0, %xmm1
        vmovsd  %xmm1, (%rsi,%rcx,8)
        incq    %rcx
        jmp     .Lscalar_loop

.Ldone:
        vzeroupper
        ret
