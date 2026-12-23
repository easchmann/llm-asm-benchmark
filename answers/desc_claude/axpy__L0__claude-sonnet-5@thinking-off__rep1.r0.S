# void axpy(long n, double a, const double *x, double *y)
# System V AMD64 ABI:
#   rdi = n
#   xmm0 = a
#   rsi = x
#   rdx = y

.globl axpy
.type axpy,@function

axpy:
    testq   %rdi, %rdi
    jle     .Ldone

    # broadcast a into ymm1 for AVX path
    vmovddup %xmm0, %xmm0        # xmm0 = [a, a]
    vinsertf128 $1, %xmm0, %ymm0, %ymm1   # ymm1 = [a,a,a,a]

    movq    %rdi, %rcx
    xorq    %rax, %rax

    # process 4 doubles at a time with AVX
    movq    %rcx, %r8
    shrq    $2, %r8              # number of 4-wide iterations
    testq   %r8, %r8
    jz      .Ltail_setup

.Lavx_loop:
    vmovupd (%rsi,%rax,8), %ymm2        # load x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm3        # load y[i..i+3]
    vmulpd  %ymm1, %ymm2, %ymm2         # a*x
    vaddpd  %ymm3, %ymm2, %ymm2         # a*x + y
    vmovupd %ymm2, (%rdx,%rax,8)        # store y[i..i+3]
    addq    $4, %rax
    decq    %r8
    jnz     .Lavx_loop

.Ltail_setup:
    vzeroupper

.Ltail_loop:
    cmpq    %rcx, %rax
    jge     .Ldone
    movsd   (%rsi,%rax,8), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   (%rdx,%rax,8), %xmm2
    movsd   %xmm2, (%rdx,%rax,8)
    incq    %rax
    jmp     .Ltail_loop

.Ldone:
    ret

.size axpy, .-axpy
