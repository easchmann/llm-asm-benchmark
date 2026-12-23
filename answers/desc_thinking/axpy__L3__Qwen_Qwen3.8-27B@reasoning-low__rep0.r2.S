.globl axpy
.type axpy, @function

axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    vbroadcastsd %xmm0, %ymm0
    movq %rdi, %rcx

    cmpq $8, %rcx
    jb   .Lscalar

.Lmain:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%rdx), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)
    addq    $64, %rsi
    addq    $64, %rdx
    subq    $8, %rcx
    cmpq    $8, %rcx
    jge     .Lmain

.Lscalar:
    testq %rcx, %rcx
    je    .Ldone
.Lscalar_loop:
    vmulsd  (%rsi), %xmm0, %xmm1
    vaddsd  (%rdx), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jne     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.size axpy, .-axpy
