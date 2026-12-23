    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone
    pcmpeqd %xmm7, %xmm7
    psrlq   $1, %xmm7
    movsd   .Lc085(%rip), %xmm8
    movsd   .Lc010(%rip), %xmm9
    movsd   .Lc075(%rip), %xmm10
    movsd   .Lc050(%rip), %xmm11
    movsd   .Lc1(%rip), %xmm12
    movsd   .Lceps(%rip), %xmm13
    xorpd   %xmm14, %xmm14
    addq    $112, %rsi
.Lloop:
    movsd   64(%rsi), %xmm0
    movsd   8(%rsi), %xmm1
    ucomisd %xmm0, %xmm1
    ja      .Lcompute
    movsd   %xmm12, (%rdx)
    jmp     .Lnext
.Lcompute:
    movsd   88(%rsi), %xmm2
    subsd   -24(%rsi), %xmm2
    andpd   %xmm7, %xmm2
    movsd   144(%rsi), %xmm3
    subsd   -80(%rsi), %xmm3
    andpd   %xmm7, %xmm3
    maxsd   %xmm13, %xmm3
    movapd  %xmm2, %xmm4
    divsd   %xmm3, %xmm4
    movapd  %xmm8, %xmm5
    subsd   %xmm4, %xmm5
    divsd   %xmm9, %xmm5
    maxsd   %xmm14, %xmm5
    minsd   %xmm12, %xmm5
    movsd   40(%rsi), %xmm6
    mulsd   32(%rsi), %xmm6
    divsd   %xmm6, %xmm2
    movapd  %xmm10, %xmm6
    subsd   %xmm2, %xmm6
    divsd   %xmm11, %xmm6
    minsd   %xmm12, %xmm6
    maxsd   %xmm6, %xmm5
    minsd   %xmm12, %xmm5
    movsd   %xmm5, (%rdx)
.Lnext:
    addq    $56, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop
.Ldone:
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 8
.Lc085: .double 0.85
.Lc010: .double 0.10
.Lc075: .double 0.75
.Lc050: .double 0.50
.Lc1:   .double 1.0
.Lceps: .double 1e-99
    .section .note.GNU-stack,"",@progbits
