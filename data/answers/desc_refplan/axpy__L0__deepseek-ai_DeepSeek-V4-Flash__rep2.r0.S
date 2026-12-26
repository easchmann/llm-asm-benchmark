    .text
    .globl axpy
    .type axpy, @function

axpy:
    # rdi = n, rsi = x, rdx = y, xmm0 = a

    # Round n down to multiple of 4
    movq    %rdi, %rax
    andq    $-4, %rax           # rax = n & -4 (end of vector loop)

    # Broadcast a to all 4 lanes of ymm0
    vbroadcastsd   %xmm0, %ymm0   # ymm0 = [a,a,a,a]

    xorl    %ecx, %ecx          # i = 0 (index, use 32-bit but sign-extend addresses)

    # Vector loop: while (i < rax) step 4
.Lvector_loop:
    cmpq    %rax, %rcx
    jge     .Lscalar_loop       # if i >= end, skip vector loop

    # Load x[i..i+3] and y[i..i+3] (unaligned)
    vmovupd (%rsi,%rcx,8), %ymm1   # ymm1 = x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1    # ymm1 = a * x[i..i+3]
    vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1   # ymm1 = a*x[i..i+3] + y[i..i+3]
    vmovupd %ymm1, (%rdx,%rcx,8)   # store back to y

    addq    $4, %rcx
    jmp     .Lvector_loop

.Lscalar_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    # y[i] = a * x[i] + y[i]
    vmovsd  (%rsi,%rcx,8), %xmm1   # x[i] (scalar)
    vmulsd  %xmm0, %xmm1, %xmm1    # a * x[i]
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1   # + y[i]
    vmovsd  %xmm1, (%rdx,%rcx,8)

    incq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy
