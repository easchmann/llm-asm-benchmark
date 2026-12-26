    .text
    .globl scal
    .type scal, @function

scal:
    movq    %rdi, %rax              # rax = n
    vmovddup %xmm0, %ymm0          # ymm0 = [a, a, a, a] (broadcast)

    cmpq    $4, %rax
    jb      .Ltail

.Lmain:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi
    subq    $4, %rax
    cmpq    $4, %rax
    jae     .Lmain

.Ltail:
    testq   %rax, %rax
    jz      .Ldone

.Ltail_loop:
    vmulsd  (%rsi), %xmm0, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rax
    jnz     .Ltail_loop

.Ldone:
    ret

    .size scal, .-scal
