    .text
    .globl scal
    .type scal, @function
scal:
    /* rdi = n, xmm0 = a, rsi = x */
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm1       /* ymm1 = a a a a */

    movq    %rdi, %rax
    shrq    $4, %rax                /* number of 16-element blocks */
    testq   %rax, %rax
    je      .Ltail4

.Lloop16:
    vmulpd  0(%rsi), %ymm1, %ymm2
    vmulpd  32(%rsi), %ymm1, %ymm3
    vmulpd  64(%rsi), %ymm1, %ymm4
    vmulpd  96(%rsi), %ymm1, %ymm5
    vmovupd %ymm2, 0(%rsi)
    vmovupd %ymm3, 32(%rsi)
    vmovupd %ymm4, 64(%rsi)
    vmovupd %ymm5, 96(%rsi)
    addq    $128, %rsi
    decq    %rax
    jne     .Lloop16

.Ltail4:
    andq    $15, %rdi
    movq    %rdi, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    je      .Ltail1

.Lloop4:
    vmulpd  0(%rsi), %ymm1, %ymm2
    vmovupd %ymm2, 0(%rsi)
    addq    $32, %rsi
    decq    %rax
    jne     .Lloop4

.Ltail1:
    andq    $3, %rdi
    je      .Lend

.Lloop1:
    vmulsd  0(%rsi), %xmm0, %xmm2
    vmovsd  %xmm2, 0(%rsi)
    addq    $8, %rsi
    decq    %rdi
    jne     .Lloop1

.Lend:
    vzeroupper
.Ldone:
    ret
    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
