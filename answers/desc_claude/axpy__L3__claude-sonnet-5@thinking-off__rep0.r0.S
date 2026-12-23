# void axpy(long n, double a, const double *x, double *y)
# rdi = n, xmm0 = a, rsi = x, rdx = y

.globl axpy
.type axpy, @function

axpy:
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm1      # broadcast a into ymm1

    movq    %rdi, %rcx
    xorq    %rax, %rax             # index

    movq    %rdi, %r8
    andq    $~3, %r8               # r8 = n rounded down to multiple of 4

.Lloop4:
    cmpq    %r8, %rax
    jge     .Ltail

    vmovupd (%rsi,%rax,8), %ymm2        # load x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm3        # load y[i..i+3]
    vfmadd231pd %ymm1, %ymm2, %ymm3     # ymm3 = x*a + y
    vmovupd %ymm3, (%rdx,%rax,8)

    addq    $4, %rax
    jmp     .Lloop4

.Ltail:
    cmpq    %rdi, %rax
    jge     .Ldone2

    vmovsd  (%rsi,%rax,8), %xmm2
    vmovsd  (%rdx,%rax,8), %xmm3
    vfmadd231sd %xmm0, %xmm2, %xmm3
    vmovsd  %xmm3, (%rdx,%rax,8)

    incq    %rax
    jmp     .Ltail

.Ldone2:
.Ldone:
    vzeroupper
    ret

.size axpy, .-axpy
