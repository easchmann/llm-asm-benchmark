    .text
    .globl scal
    .type scal, @function
scal:
    cmpq    $16, %rdi
    jb      .Ltail
    vbroadcastsd %xmm0, %ymm1
.Lloop16:
    vmulpd  (%rsi), %ymm1, %ymm2
    vmulpd  32(%rsi), %ymm1, %ymm3
    vmulpd  64(%rsi), %ymm1, %ymm4
    vmulpd  96(%rsi), %ymm1, %ymm5
    vmovupd %ymm2, (%rsi)
    vmovupd %ymm3, 32(%rsi)
    vmovupd %ymm4, 64(%rsi)
    vmovupd %ymm5, 96(%rsi)
    addq    $128, %rsi
    subq    $16, %rdi
    cmpq    $16, %rdi
    jae     .Lloop16
    vzeroupper
.Ltail:
    testq   %rdi, %rdi
    jz      .Ldone
.Lloop1:
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lloop1
.Ldone:
    ret
    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
