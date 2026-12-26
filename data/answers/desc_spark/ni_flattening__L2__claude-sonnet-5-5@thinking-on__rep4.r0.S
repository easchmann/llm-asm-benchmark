    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone
    movsd   .Lc085(%rip), %xmm8
    movsd   .Lc075(%rip), %xmm9
    movsd   .Lc025(%rip), %xmm10
    movapd  %xmm8, %xmm11
    subsd   %xmm9, %xmm11          # 0.85 - 0.75
    movapd  %xmm9, %xmm12
    subsd   %xmm10, %xmm12         # 0.75 - 0.25
    movsd   .Leta(%rip), %xmm13
    movsd   .Lone(%rip), %xmm14
    movsd   .Lmask(%rip), %xmm15
    xorpd   %xmm7, %xmm7
    addq    $112, %rsi             # point at cell 0
.Lloop:
    movsd   8(%rsi), %xmm0         # u_i
    movsd   64(%rsi), %xmm6        # u_{i+1}
    ucomisd %xmm6, %xmm0
    ja      .Lcompute
    movsd   %xmm14, (%rdx)
    jmp     .Lnext
.Lcompute:
    movsd   88(%rsi), %xmm1
    subsd   -24(%rsi), %xmm1
    andpd   %xmm15, %xmm1          # dp
    movsd   144(%rsi), %xmm2
    subsd   -80(%rsi), %xmm2
    andpd   %xmm15, %xmm2
    maxsd   %xmm13, %xmm2
    movapd  %xmm1, %xmm3
    divsd   %xmm2, %xmm3           # b
    movapd  %xmm8, %xmm4
    subsd   %xmm3, %xmm4
    divsd   %xmm11, %xmm4
    minsd   %xmm14, %xmm4
    maxsd   %xmm7, %xmm4           # a
    movsd   40(%rsi), %xmm5
    mulsd   32(%rsi), %xmm5
    divsd   %xmm5, %xmm1           # Z
    movapd  %xmm9, %xmm2
    subsd   %xmm1, %xmm2
    divsd   %xmm12, %xmm2
    minsd   %xmm14, %xmm2
    maxsd   %xmm4, %xmm2
    movsd   %xmm2, (%rdx)
.Lnext:
    addq    $56, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop
.Ldone:
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.Lmask: .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff
.Lc085: .double 0.85
.Lc075: .double 0.75
.Lc025: .double 0.25
.Leta:  .double 1e-99
.Lone:  .double 1.0
    .section .note.GNU-stack,"",@progbits
