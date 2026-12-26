    .globl axpy
    .type axpy, @function

axpy:
    movq    %rdi, %rcx
    vbroadcastsd %xmm0, %ymm0
    shrq    $2, %rcx
    cmpq    $1, %rcx
    jb      .Ltail

.Lloop4:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%rdx), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lloop4

.Ltail:
    movq    %rdi, %r9
    andq    $3, %r9
    testq   %r9, %r9
    jz      .Ldone

.Ltail_loop:
    movsd   (%rsi), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   (%rdx), %xmm2
    movsd   %xmm2, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r9
    jnz     .Ltail_loop

.Ldone:
    ret
