# void axpy(long n, double a, const double *x, double *y)
# y[i] = a * x[i] + y[i]

    .text
    .globl axpy
    .type   axpy, @function
axpy:
    # System V: n -> rdi, a -> xmm0, x -> rsi, y -> rdx
    movq    %rdi, %rax          # rax = n
    andq    $-4, %rax           # rax = n & -4, end index of vector part
    vbroadcastsd %xmm0, %ymm0   # ymm0 = {a,a,a,a} (low lane still a)
    xorl    %ecx, %ecx          # rcx = i = 0

    jmp     .Lvec_check
.Lvec_loop:
    vmovupd (%rsi,%rcx,8), %ymm1    # x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1     # a * x[i..i+3]
    vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1   # + y[i..i+3]
    vmovupd %ymm1, (%rdx,%rcx,8)    # y[i..i+3] = result
    addq    $4, %rcx
.Lvec_check:
    cmpq    %rax, %rcx
    jb      .Lvec_loop

.Lscalar_loop:
    cmpq    %rdi, %rcx          # while (i < n)
    jae     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1    # x[i]
    vmulsd  %xmm0, %xmm1, %xmm1     # a * x[i]
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1   # + y[i]
    vmovsd  %xmm1, (%rdx,%rcx,8)    # y[i] = result
    incq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size   axpy, .-axpy
