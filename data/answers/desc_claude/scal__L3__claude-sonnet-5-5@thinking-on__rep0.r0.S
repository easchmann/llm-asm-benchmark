    .text
    .globl scal
    .type scal, @function
scal:
    movq    %rdi, %rcx
    unpcklpd %xmm0, %xmm0        # broadcast a to both lanes
    shrq    $3, %rcx             # n / 8 blocks
    jz      .Ltail2
.Lloop8:
    movupd  (%rsi), %xmm1
    movupd  16(%rsi), %xmm2
    movupd  32(%rsi), %xmm3
    movupd  48(%rsi), %xmm4
    mulpd   %xmm0, %xmm1
    mulpd   %xmm0, %xmm2
    mulpd   %xmm0, %xmm3
    mulpd   %xmm0, %xmm4
    movupd  %xmm1, (%rsi)
    movupd  %xmm2, 16(%rsi)
    movupd  %xmm3, 32(%rsi)
    movupd  %xmm4, 48(%rsi)
    addq    $64, %rsi
    decq    %rcx
    jnz     .Lloop8
.Ltail2:
    movq    %rdi, %rcx
    andq    $7, %rcx             # remaining 0..7
    movq    %rcx, %rdx
    shrq    $1, %rdx             # pairs
    jz      .Ltail1
.Lloop2:
    movupd  (%rsi), %xmm1
    mulpd   %xmm0, %xmm1
    movupd  %xmm1, (%rsi)
    addq    $16, %rsi
    decq    %rdx
    jnz     .Lloop2
.Ltail1:
    testq   $1, %rcx
    jz      .Ldone
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi)
.Ldone:
    ret
    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
