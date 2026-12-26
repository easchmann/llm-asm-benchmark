# void axpy(long n, double a, const double *x, double *y)
# rdi = n, xmm0 = a, rsi = x, rdx = y

.globl axpy
.type axpy,@function

axpy:
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm0      # broadcast a into all 4 lanes

    xorq    %rax, %rax             # i = 0
    movq    %rdi, %rcx
    andq    $~3, %rcx              # rcx = n rounded down to multiple of 4

.Lloop4:
    cmpq    %rcx, %rax
    jge     .Lrem

    vmovupd (%rsi,%rax,8), %ymm1       # x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm2       # y[i..i+3]
    vfmadd213pd %ymm2, %ymm0, %ymm1    # ymm1 = a*x + y
    vmovupd %ymm1, (%rdx,%rax,8)

    addq    $4, %rax
    jmp     .Lloop4

.Lrem:
    cmpq    %rdi, %rax
    jge     .Ldone

    vmovsd  (%rsi,%rax,8), %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    vfmadd213sd %xmm2, %xmm0, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)

    incq    %rax
    jmp     .Lrem

.Ldone:
    vzeroupper
    ret

.size axpy,.-axpy
