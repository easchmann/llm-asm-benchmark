.globl axpy
.type axpy, @function

axpy:
    subq    $8, %rsp
    movsd   %xmm0, (%rsp)
    vbroadcastsd (%rsp), %ymm0
    movq    %rdi, %rcx

    cmpq    $8, %rcx
    jb      .Lremainder

.Lmain:
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd (%rdx), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    addq    $64, %rsi
    addq    $64, %rdx
    subq    $8, %rcx
    cmpq    $8, %rcx
    jge     .Lmain

.Lremainder:
.Lscalar:
    testq   %rcx, %rcx
    je      .Ldone
    vmovsd  (%rsi), %xmm5
    vmulsd  (%rsp), %xmm5, %xmm4
    vaddsd  (%rdx), %xmm4, %xmm4
    movsd   %xmm4, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jmp     .Lscalar

.Ldone:
    addq    $8, %rsp
    vzeroupper
    ret

.size axpy, .-axpy
