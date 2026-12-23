    .text
    .globl  axpy
    .type   axpy, @function

# void axpy(long n, double a, const double *x, double *y)
#   rdi = n, xmm0 = a, rsi = x, rdx = y
#   rcx = i, rax = n & -4 (end of vector part), ymm0 = a broadcast
axpy:
    movq    %rdi, %rax
    andq    $-4, %rax                # rax = n - (n % 4)
    xorl    %ecx, %ecx               # i = 0
    vbroadcastsd %xmm0, %ymm0        # ymm0 = [a, a, a, a] (xmm0 still = a)

    # ---- vector part: 4 doubles per iteration ----
    testq   %rax, %rax
    jle     .Ltail                   # skip if n < 4
.Lvec:
    vmovupd (%rsi,%rcx,8), %ymm1     # load x[i..i+3] (unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1      # a * x[i..i+3]
    vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1   # + y[i..i+3]
    vmovupd %ymm1, (%rdx,%rcx,8)     # store y[i..i+3]
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lvec

    # ---- scalar part: remaining n % 4 elements ----
.Ltail:
    cmpq    %rdi, %rcx
    jge     .Ldone
.Lscalar:
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1      # a * x[i]
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1   # + y[i]
    vmovsd  %xmm1, (%rdx,%rcx,8)
    addq    $1, %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar

.Ldone:
    vzeroupper
    ret
    .size   axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
