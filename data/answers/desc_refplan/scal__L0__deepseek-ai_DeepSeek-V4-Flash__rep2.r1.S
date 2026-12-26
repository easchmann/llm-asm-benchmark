    .text

    .globl scal
    .type scal, @function

scal:
    # rdi = n, rsi = x, xmm0 = a
    testq   %rdi, %rdi
    jle     .Ldone

    # Save a in xmm2 for scalar use
    vmovapd %xmm0, %xmm2

    # Broadcast a into ymm0 for vector loop
    vbroadcastsd %xmm2, %ymm0

    # Vector loop count = n & -4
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
    movsd   (%rsi,%rdx,8), %xmm1
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, (%rsi,%rdx,8)
    incq    %rdx
    cmpq    %rdi, %rdx
    jl      .Lscalar_loop

.Lvzeroupper:
    vzeroupper
.Ldone:
    ret

    .size scal, .-scal
