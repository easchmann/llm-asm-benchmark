    .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n, xmm0 = a, rsi = x
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm1       # ymm1 = [a,a,a,a]

    movq    %rdi, %rcx
    shrq    $4, %rcx                # number of 16-element blocks
    jz      .Ltail8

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

.Ltail8:
    andq    $15, %rdi
    jz      .Lend

    cmpq    $8, %rdi
    jb      .Ltail4
    vmulpd  (%rsi), %ymm1, %ymm2
    vmulpd  32(%rsi), %ymm1, %ymm3
    vmovupd %ymm2, (%rsi)
    vmovupd %ymm3, 32(%rsi)
    addq    $64, %rsi
    subq    $8, %rdi
    jz      .Lend

.Ltail4:
    cmpq    $4, %rdi
    jb      .Ltail2
    vmulpd  (%rsi), %ymm1, %ymm2
    vmovupd %ymm2, (%rsi)
    addq    $32, %rsi
    subq    $4, %rdi
    jz      .Lend

.Ltail2:
    cmpq    $2, %rdi
    jb      .Ltail1
    vmulpd  (%rsi), %xmm1, %xmm2
    vmovupd %xmm2, (%rsi)
    addq    $16, %rsi
    subq    $2, %rdi
    jz      .Lend

.Ltail1:
    testq   %rdi, %rdi
    jz      .Lend
    vmulsd  (%rsi), %xmm1, %xmm2
    vmovsd  %xmm2, (%rsi)

.Lend:
    vzeroupper
.Ldone:
    ret
    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
