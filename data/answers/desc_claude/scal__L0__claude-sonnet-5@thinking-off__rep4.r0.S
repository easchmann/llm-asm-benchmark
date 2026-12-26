// void scal(long n, double a, double *x)
// n = %rdi, a = %xmm0, x = %rsi
.globl scal
.type scal, @function
scal:
    testq   %rdi, %rdi
    jle     .Ldone

    vmovddup %xmm0, %xmm0        // xmm0 = [a, a]
    vinsertf128 $1, %xmm0, %ymm0, %ymm1  // ymm1 = [a,a,a,a]

    movq    %rdi, %rcx
    andq    $3, %rcx             // remainder for 4-wide loop
    movq    %rdi, %rdx
    subq    %rcx, %rdx           // rdx = n rounded down to multiple of 4

    xorq    %rax, %rax
    cmpq    $4, %rdx
    jl      .Ltail_setup

.Lmain_loop:
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rax,8)
    addq    $4, %rax
    cmpq    %rdx, %rax
    jl      .Lmain_loop

.Ltail_setup:
    cmpq    %rdi, %rax
    jge     .Ldone_vzero

.Ltail_loop:
    vmovsd  (%rsi,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Ltail_loop

.Ldone_vzero:
    vzeroupper
.Ldone:
    ret
.size scal, .-scal
