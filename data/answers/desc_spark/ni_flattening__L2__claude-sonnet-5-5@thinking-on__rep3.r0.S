    .text
    .globl ni_flattening
    .type ni_flattening,@function
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone
    leaq    112(%rsi), %rsi
    movsd   .Lc085(%rip), %xmm8
    movsd   .Lc075(%rip), %xmm9
    movsd   .Lc025(%rip), %xmm10
    movsd   .Lc1(%rip), %xmm11
    movsd   .Leta(%rip), %xmm12
    movapd  %xmm8, %xmm13
    subsd   %xmm9, %xmm13
    movapd  %xmm9, %xmm14
    subsd   %xmm10, %xmm14
    xorpd   %xmm15, %xmm15
.Lloop:
    movsd   64(%rsi), %xmm0
    movsd   8(%rsi), %xmm1
    ucomisd %xmm0, %xmm1
    ja      .Lcalc
    movsd   %xmm11, (%rdx)
    jmp     .Lnext
.Lcalc:
    movsd   88(%rsi), %xmm0
    subsd   -24(%rsi), %xmm0
    movapd  %xmm15, %xmm1
    subsd   %xmm0, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   144(%rsi), %xmm2
    subsd   -80(%rsi), %xmm2
    movapd  %xmm15, %xmm3
    subsd   %xmm2, %xmm3
    maxsd   %xmm3, %xmm2
    maxsd   %xmm12, %xmm2
    movapd  %xmm0, %xmm4
    divsd   %xmm2, %xmm4
    movapd  %xmm8, %xmm5
    subsd   %xmm4, %xmm5
    divsd   %xmm13, %xmm5
    minsd   %xmm11, %xmm5
    maxsd   %xmm15, %xmm5
    movsd   40(%rsi), %xmm6
    mulsd   32(%rsi), %xmm6
    movapd  %xmm0, %xmm7
    divsd   %xmm6, %xmm7
    movapd  %xmm9, %xmm3
    subsd   %xmm7, %xmm3
    divsd   %xmm14, %xmm3
    minsd   %xmm11, %xmm3
    maxsd   %xmm5, %xmm3
    movsd   %xmm3, (%rdx)
.Lnext:
    addq    $56, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop
.Ldone:
    ret
    .size ni_flattening,.-ni_flattening

    .section .rodata
    .align 8
.Lc085: .double 0.85
.Lc075: .double 0.75
.Lc025: .double 0.25
.Lc1:   .double 1.0
.Leta:  .double 1e-99
    .section .note.GNU-stack,"",@progbits
