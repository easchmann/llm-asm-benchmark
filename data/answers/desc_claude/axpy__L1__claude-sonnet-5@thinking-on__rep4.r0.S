.text
.globl axpy
.type axpy, @function
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm1      # ymm1 = a a a a

    movq    %rdi, %rcx
    shrq    $2, %rcx
    jz      .Lrem

.Lloop4:
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lloop4

.Lrem:
    andq    $3, %rdi
    jz      .Ldone2

.Lloop1:
    vmovsd  (%rsi), %xmm2
    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop1

.Ldone2:
    vzeroupper
.Ldone:
    ret

.size axpy, .-axpy
