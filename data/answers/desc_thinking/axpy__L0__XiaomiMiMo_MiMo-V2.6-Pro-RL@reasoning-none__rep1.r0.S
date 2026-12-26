    .text
    .globl axpy
    .type axpy, @function
axpy:
    mov     %rdi, %rcx          # rcx = n (counter)
    vbroadcastsd %xmm0, %ymm0   # ymm0 = a broadcast to 4 lanes

    cmp     $4, %rcx
    jb      .Lremainder

.Lmain:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%rdx), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)

    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rcx
    cmp     $4, %rcx
    jae     .Lmain

    vzeroupper

    test    %rcx, %rcx
    jz      .Ldone

.Lremainder:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1  # xmm0 low lane = a
    vaddsd  (%rdx), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)

    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Lremainder

.Ldone:
    ret
    .size axpy, .-axpy
