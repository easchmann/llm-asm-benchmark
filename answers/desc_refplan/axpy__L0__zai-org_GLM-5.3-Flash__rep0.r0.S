# void axpy(long n, double a, const double *x, double *y)
# computes y[i] = a * x[i] + y[i] for i in [0, n)
# System V AMD64: n in rdi, a in xmm0, x in rsi, y in rdx

    .text
    .globl axpy
    .type  axpy, @function
axpy:
    # rax = n & -4  (end index of the vectorized part)
    movq    %rdi, %rax
    andq    $-4, %rax

    # broadcast a into all lanes of ymm0 (low double still == a)
    vbroadcastsd %xmm0, %ymm0

    # rcx = element index i
    xorl    %ecx, %ecx

    # ---------- vector loop: 4 doubles per iteration ----------
    testq   %rax, %rax
    je      .Lscalar
.Lvec:
    vmulpd  (%rsi,%rcx,8), %ymm0, %ymm1
    vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rcx,8)
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jb      .Lvec

.Lscalar:
    # ---------- scalar loop: remaining n mod 4 doubles ----------
    cmpq    %rdi, %rcx
    jae     .Ldone
.Lscl:
    vmulsd  (%rsi,%rcx,8), %xmm0, %xmm1
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lscl

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy
