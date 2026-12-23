    .text
    .globl  axpy
    .type   axpy, @function
axpy:
    # ymm0 = [a, a, a, a]
    vbroadcastsd %xmm0, %ymm0

    # Main loop: 16 elements per iteration.
    cmpq    $16, %rdi
    jb      .Lvector4

    .p2align 4
.Lloop16:
    vmovupd  0(%rsi), %ymm1
    vmovupd 32(%rsi), %ymm2
    vmovupd 64(%rsi), %ymm3
    vmovupd 96(%rsi), %ymm4

    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm0, %ymm3, %ymm3
    vmulpd  %ymm0, %ymm4, %ymm4

    vaddpd   0(%rdx), %ymm1, %ymm1
    vaddpd  32(%rdx), %ymm2, %ymm2
    vaddpd  64(%rdx), %ymm3, %ymm3
    vaddpd  96(%rdx), %ymm4, %ymm4

    vmovupd %ymm1,  0(%rdx)
    vmovupd %ymm2, 32(%rdx)
    vmovupd %ymm3, 64(%rdx)
    vmovupd %ymm4, 96(%rdx)

    addq    $128, %rsi
    addq    $128, %rdx
    subq    $16, %rdi
    cmpq    $16, %rdi
    jae     .Lloop16

    # Process four elements at a time.
.Lvector4:
    cmpq    $4, %rdi
    jb      .Ltail

    .p2align 4
.Lloop4:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%rdx), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jae     .Lloop4

    # At most three scalar elements remain.
.Ltail:
    testq   %rdi, %rdi
    jz      .Ldone

    .p2align 4
.Ltail_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdx), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size   axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
