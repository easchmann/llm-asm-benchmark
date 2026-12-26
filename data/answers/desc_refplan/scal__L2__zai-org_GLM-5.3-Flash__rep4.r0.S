# void scal(long n, double a, double *x)
# x = a * x, computed in place.
# System V AMD64: n in rdi, a in xmm0, x in rsi.

        .text
        .globl scal
        .type   scal, @function
scal:
        # rax = n & -4  (number of elements handled by the vector loop)
        movq    %rdi, %rax
        andq    $-4, %rax

        # ymm0 = broadcast a into all four lanes
        vbroadcastsd    %xmm0, %ymm0

        xorl    %ecx, %ecx          # i = 0
        testq   %rax, %rax
        jz      .Lscalar

.Lvec:
        vmulpd  (%rsi,%rcx,8), %ymm0, %ymm1
        vmovupd %ymm1, (%rsi,%rcx,8)
        addq    $4, %rcx
        cmpq    %rax, %rcx
        jb      .Lvec

.Lscalar:
        # i = rax (first index past the vector part); while i < n
        movq    %rax, %rcx
        cmpq    %rdi, %rcx
        jae     .Ldone
.Lscalar_loop:
        vmulsd  (%rsi,%rcx,8), %xmm0, %xmm1
        vmovsd  %xmm1, (%rsi,%rcx,8)
        incq    %rcx
        cmpq    %rdi, %rcx
        jb      .Lscalar_loop

.Ldone:
        vzeroupper
        ret
        .size   scal, .-scal
