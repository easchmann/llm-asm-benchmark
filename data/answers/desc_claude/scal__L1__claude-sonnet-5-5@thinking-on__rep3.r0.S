    .text
    .globl scal
    .type scal, @function
scal:
    movq    %rdi, %rcx
    unpcklpd %xmm0, %xmm0        # broadcast a into both lanes
    shrq    $3, %rcx             # number of 8-element blocks
    jz      .Lpair_check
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
.Lpair_check:
    andq    $7, %rdi             # remaining elements (0..7)
    movq    %rdi, %rcx
    shrq    $1, %rcx             # number of pairs
    jz      .Ltail
.Lloop2:
    movupd  (%rsi), %xmm1
    mulpd   %xmm0, %xmm1
    movupd  %xmm1, (%rsi)
    addq    $16, %rsi
    decq    %rcx
    jnz     .Lloop2
.Ltail:
    testq   $1, %rdi
    jz      .Ldone
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi)
.Ldone:
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
