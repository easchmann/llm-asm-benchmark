    .text
    .globl axpy
    .type axpy, @function

axpy:
    # Arguments (System V):
    # rdi = n
    # rsi = x
    # rdx = y
    # xmm0 = a

    # rcx = n (save for scalar loop)
    movq    %rdi, %rcx

    # rax = n rounded down to multiple of 4 (element count for vector part)
    andq    $-4, %rdi
    movq    %rdi, %rax

    # Broadcast a into ymm0
    vmovsd  %xmm0, %xmm1
    vbroadcastsd %xmm1, %ymm0

    # rdi = 0 (element index)
    xorl    %edi, %edi

    # Vector loop: while rdi < rax, step 4
    testq   %rax, %rax
    jle     .Lscalar_start

.Lvector_loop:
    # Address = base + 8 * index
    # x[i..i+3]
    vmovup  8*(%rdi)(%rsi), %ymm1       # ymm1 = x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1         # ymm1 = a * x
    vaddpd  8*(%rdi)(%rdx), %ymm1, %ymm1 # ymm1 = a*x + y
    vmovup  %ymm1, 8*(%rdi)(%rdx)        # store to y

    addq    $4, %rdi
    cmpq    %rax, %rdi
    jl      .Lvector_loop

.Lscalar_start:
    # Scalar loop: while rdi < rcx, step 1
    testq   %rcx, %rcx
    jle     .Ldone

.Lscalar_loop:
    # y[i] = y[i] + a * x[i]
    vmulsd  8*(%rdi)(%rsi), %xmm0, %xmm1  # xmm1 = a * x[i]
    vaddsd  8*(%rdi)(%rdx), %xmm1, %xmm1  # xmm1 = a*x[i] + y[i]
    vmovsd  %xmm1, 8*(%rdi)(%rdx)         # store to y[i]

    addq    $1, %rdi
    cmpq    %rcx, %rdi
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
