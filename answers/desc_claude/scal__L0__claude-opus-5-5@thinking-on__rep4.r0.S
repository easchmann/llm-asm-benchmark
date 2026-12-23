    .text
    .globl  scal
    .type   scal, @function
# void scal(long n, double a, double *x)
# rdi = n, xmm0 = a, rsi = x
scal:
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm0          # ymm0 = {a,a,a,a}
    xorq    %rax, %rax                 # i = 0

    # Main loop: 16 doubles per iteration
    movq    %rdi, %rcx
    andq    $-16, %rcx
    jz      .Ltail4
.Lloop16:
    vmulpd  (%rsi,%rax,8), %ymm0, %ymm1
    vmulpd  32(%rsi,%rax,8), %ymm0, %ymm2
    vmulpd  64(%rsi,%rax,8), %ymm0, %ymm3
    vmulpd  96(%rsi,%rax,8), %ymm0, %ymm4
    vmovupd %ymm1, (%rsi,%rax,8)
    vmovupd %ymm2, 32(%rsi,%rax,8)
    vmovupd %ymm3, 64(%rsi,%rax,8)
    vmovupd %ymm4, 96(%rsi,%rax,8)
    addq    $16, %rax
    cmpq    %rcx, %rax
    jb      .Lloop16

.Ltail4:
    # 4 doubles per iteration
    movq    %rdi, %rcx
    andq    $-4, %rcx
    cmpq    %rcx, %rax
    jae     .Ltail1
.Lloop4:
    vmulpd  (%rsi,%rax,8), %ymm0, %ymm1
    vmovupd %ymm1, (%rsi,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lloop4

.Ltail1:
    # Remaining scalars
    cmpq    %rdi, %rax
    jae     .Lend
.Lloop1:
    vmulsd  (%rsi,%rax,8), %xmm0, %xmm1
    vmovsd  %xmm1, (%rsi,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lloop1

.Lend:
    vzeroupper
.Ldone:
    ret
    .size   scal, .-scal
    .section .note.GNU-stack,"",@progbits
