    .text

    .globl scal
    .type scal, @function

scal:
    # rdi = n, rsi = x, xmm0 = a
    testq   %rdi, %rdi
    jle     .Ldone

    # Broadcast a into ymm0 (we will use it for the vector loop)
    vbroadcastsd %xmm0, %ymm0

    # Vector loop count = n & -4 (n rounded down to multiple of 4)
    movq    %rdi, %rax
    andq    $-4, %rax
    je      .Lscalar

    # Vector loop: i = 0, step 4
    xorl    %ecx, %ecx
.Lvector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rcx,8)
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lvector_loop

.Lscalar:
    # Scalar loop: i = rcx (or 0 if vector part didn't run)
    movq    %rcx, %rdx
    cmpq    %rdi, %rdx
    jge     .Lvzeroupper

.Lscalar_loop:
    vmovsd  (%rsi,%rdx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rdx,8)
    incq    %rdx
    cmpq    %rdi, %rdx
    jl      .Lscalar_loop

.Lvzeroupper:
    vzeroupper
.Ldone:
    ret

    .size scal, .-scal
