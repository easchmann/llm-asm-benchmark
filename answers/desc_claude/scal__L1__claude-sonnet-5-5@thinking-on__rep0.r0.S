    .text
    .globl scal
    .type scal, @function
scal:
    vbroadcastsd %xmm0, %ymm1
    movq    %rdi, %rcx
    shrq    $4, %rcx            # number of 16-element blocks
    jz      .Ltail4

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
    decq    %rcx
    jnz     .Lloop16

.Ltail4:
    movq    %rdi, %rcx
    andq    $15, %rcx
    shrq    $2, %rcx            # remaining 4-element blocks (0..3)
    jz      .Ltail1

.Lloop4:
    vmulpd  (%rsi), %ymm1, %ymm2
    vmovupd %ymm2, (%rsi)
    addq    $32, %rsi
    decq    %rcx
    jnz     .Lloop4

.Ltail1:
    andq    $3, %rdi
    jz      .Ldone

.Lloop1:
    vmulsd  (%rsi), %xmm0, %xmm2
    vmovsd  %xmm2, (%rsi)
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lloop1

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
