.globl axpy
.type axpy, @function
axpy:
    # rdi = n (long)
    # rsi = a (double bits)
    # rdx = x (const double*)
    # rcx = y (double*)

    movq    %rsi, %xmm0           # move scalar a to xmm0
    vbroadcastsd %xmm0, %ymm0     # broadcast a to all 4 lanes of ymm0

    testq   %rdi, %rdi
    jz      .Ldone

.Lvector_loop:
    cmpq    $4, %rdi
    jl      .Lscalar_loop

    vmovupd (%rdx), %ymm1         # load 4 doubles from x (unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1   # ymm1 = a * x[i..i+3]
    vaddpd  (%rcx), %ymm1, %ymm1  # ymm1 += y[i..i+3]
    vmovupd %ymm1, (%rcx)         # store back to y (unaligned)

    addq    $32, %rdx             # advance x by 4*8 = 32 bytes
    addq    $32, %rcx             # advance y by 32 bytes
    subq    $4, %rdi              # decrease n by 4
    jmp     .Lvector_loop

.Lscalar_loop:
    testq   %rdi, %rdi
    jz      .Ldone

    vmovsd  (%rdx), %xmm1         # load one double from x
    vmulsd  %xmm0, %xmm1, %xmm1   # xmm1 = a * x[i]
    vaddsd  (%rcx), %xmm1, %xmm1  # xmm1 += y[i]
    vmovsd  %xmm1, (%rcx)         # store back to y

    addq    $8, %rdx
    addq    $8, %rcx
    decq    %rdi
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
.size axpy, .-axpy
