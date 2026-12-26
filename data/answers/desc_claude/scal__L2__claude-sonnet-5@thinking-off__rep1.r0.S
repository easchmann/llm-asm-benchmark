# void scal(long n, double a, double *x)
# n = %rdi, a = %xmm0, x = %rsi
#
# x[i] = a * x[i] for i in [0, n)

.globl scal
.type scal, @function

scal:
    testq   %rdi, %rdi
    jle     .Ldone

    # broadcast a into ymm1
    vmovsd  %xmm0, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm1

    movq    %rdi, %rcx
    xorq    %rax, %rax

    # process 16 doubles (4 ymm registers) per iteration
    movq    %rcx, %rdx
    andq    $-16, %rdx
    testq   %rdx, %rdx
    jz      .LskipUnroll

.Lloop16:
    vmulpd  (%rsi,%rax,8), %ymm1, %ymm2
    vmovupd %ymm2, (%rsi,%rax,8)

    vmulpd  32(%rsi,%rax,8), %ymm1, %ymm3
    vmovupd %ymm3, 32(%rsi,%rax,8)

    vmulpd  64(%rsi,%rax,8), %ymm1, %ymm4
    vmovupd %ymm4, 64(%rsi,%rax,8)

    vmulpd  96(%rsi,%rax,8), %ymm1, %ymm5
    vmovupd %ymm5, 96(%rsi,%rax,8)

    addq    $16, %rax
    cmpq    %rdx, %rax
    jb      .Lloop16

.LskipUnroll:
    # process remaining in groups of 4 (ymm)
    movq    %rcx, %rdx
    andq    $-4, %rdx
    cmpq    %rdx, %rax
    jae     .Lscalar_tail

.Lloop4:
    vmulpd  (%rsi,%rax,8), %ymm1, %ymm2
    vmovupd %ymm2, (%rsi,%rax,8)
    addq    $4, %rax
    cmpq    %rdx, %rax
    jb      .Lloop4

.Lscalar_tail:
    cmpq    %rcx, %rax
    jae     .Ldone_vzero

.Lscalar_loop:
    vmulsd  (%rsi,%rax,8), %xmm0, %xmm2
    vmovsd  %xmm2, (%rsi,%rax,8)
    incq    %rax
    cmpq    %rcx, %rax
    jb      .Lscalar_loop

.Ldone_vzero:
    vzeroupper

.Ldone:
    ret

.size scal, .-scal
