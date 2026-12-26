# void axpy(long n, double a, const double *x, double *y)
# rdi = n, xmm0 = a, rsi = x, rdx = y
.globl axpy
.type axpy, @function

axpy:
    testq   %rdi, %rdi
    jle     .Ldone

    vmovddup %xmm0, %xmm0        # broadcast a into xmm0 (low 2 of ymm later)
    vmovapd  %xmm0, %xmm1
    vinsertf128 $1, %xmm1, %ymm0, %ymm0   # ymm0 = [a,a,a,a]

    xorq    %rax, %rax
    movq    %rdi, %rcx
    andq    $~3, %rcx            # rcx = n rounded down to multiple of 4

    cmpq    $0, %rcx
    je      .Ltail

.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm1      # x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm2      # y[i..i+3]
    vfmadd231pd %ymm1, %ymm0, %ymm2   # ymm2 = ymm1*ymm0 + ymm2
    vmovupd %ymm2, (%rdx,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lloop4

.Ltail:
    cmpq    %rdi, %rax
    jge     .Lend

.Ltail_loop:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    vfmadd231sd %xmm1, %xmm0, %xmm2
    vmovsd  %xmm2, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Ltail_loop

.Lend:
    vzeroupper
.Ldone:
    ret

.size axpy, .-axpy
