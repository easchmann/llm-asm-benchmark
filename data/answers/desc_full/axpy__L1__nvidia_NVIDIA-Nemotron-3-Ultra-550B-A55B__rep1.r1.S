.globl axpy
.type axpy, @function
axpy:
    # System V AMD64 ABI:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (const double*)
    # rdx = y (double*)

    # Broadcast scalar a to all lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    testq   %rdi, %rdi
    jle     .Ldone

    # Vector loop: process 4 doubles per iteration (AVX2, 256-bit)
    cmpq    $4, %rdi
    jl      .Lscalar_loop

.Lvector_loop:
    vmovupd (%rsi), %ymm1          # load 4 doubles from x (unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1    # ymm1 = a * x[i..i+3]
    vaddpd  (%rdx), %ymm1, %ymm1   # ymm1 += y[i..i+3]
    vmovupd %ymm1, (%rdx)          # store back to y (unaligned)

    addq    $32, %rsi              # advance x by 4*8 = 32 bytes
    addq    $32, %rdx              # advance y by 32 bytes
    subq    $4, %rdi               # decrease n by 4
    cmpq    $4, %rdi
    jge     .Lvector_loop

    # Scalar remainder loop
.Lscalar_loop:
    testq   %rdi, %rdi
    jz      .Ldone

    vmovsd  (%rsi), %xmm1          # load one double from x
    vmulsd  %xmm0, %xmm1, %xmm1    # xmm1 = a * x[i]
    vaddsd  (%rdx), %xmm1, %xmm1   # xmm1 += y[i]
    vmovsd  %xmm1, (%rdx)          # store back to y

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
.size axpy, .-axpy
