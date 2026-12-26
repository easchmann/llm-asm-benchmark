    .text
    .globl scal
    .type scal, @function
scal:
    testq   %rdi, %rdi
    jle     .Ldone
    vbroadcastsd %xmm0, %ymm1
    cmpq    $16, %rdi
    jl      .Lcheck4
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
    jge     .Lloop16
.Lcheck4:
    cmpq    $4, %rdi
    jl      .Ltail
.Lloop4:
    vmulpd  (%rsi), %ymm1, %ymm2
    vmovupd %ymm2, (%rsi)
    addq    $32, %rsi
    subq    $4, %rdi
    cmpq    $4, %rdi
    jge     .Lloop4
.Ltail:
    testq   %rdi, %rdi
    jle     .Lexit
.Lloop1:
    vmulsd  (%rsi), %xmm0, %xmm2
    vmovsd  %xmm2, (%rsi)
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lloop1
.Lexit:
    vzeroupper
.Ldone:
    ret
    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
