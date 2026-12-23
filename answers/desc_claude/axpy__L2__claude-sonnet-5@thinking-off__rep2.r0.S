# void axpy(long n, double a, const double *x, double *y)
# n in rdi, a in xmm0, x in rsi, y in rdx
# System V AMD64 calling convention, Linux

.globl axpy
.type axpy,@function

axpy:
    testq   %rdi, %rdi
    jle     .Ldone

    # broadcast a into ymm1
    vmovddup %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm1

    movq    %rdi, %rax      # rax = n
    xorq    %rcx, %rcx      # rcx = index

    movq    %rax, %r8
    andq    $~3, %r8        # r8 = n rounded down to multiple of 4

    testq   %r8, %r8
    je      .Ltail

.Lvec_loop:
    vmovupd (%rsi,%rcx,8), %ymm2      # load x[i..i+3]
    vmovupd (%rdx,%rcx,8), %ymm3      # load y[i..i+3]
    vfmadd231pd %ymm1, %ymm2, %ymm3   # ymm3 = x*a + y
    vmovupd %ymm3, (%rdx,%rcx,8)

    addq    $4, %rcx
    cmpq    %r8, %rcx
    jl      .Lvec_loop

.Ltail:
    cmpq    %rax, %rcx
    jge     .Ldone_vzero

.Ltail_loop:
    vmovsd  (%rsi,%rcx,8), %xmm2
    vmovsd  (%rdx,%rcx,8), %xmm3
    vfmadd231sd %xmm1, %xmm2, %xmm3
    vmovsd  %xmm3, (%rdx,%rcx,8)

    incq    %rcx
    cmpq    %rax, %rcx
    jl      .Ltail_loop

.Ldone_vzero:
    vzeroupper
.Ldone:
    ret

.size axpy,.-axpy
