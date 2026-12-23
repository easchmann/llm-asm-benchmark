    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    addq    $112, %rsi              # cell 0: q + 7*2*8
    xorpd   %xmm7, %xmm7
    movsd   c_one(%rip), %xmm8
    xorl    %ecx, %ecx
.Lloop:
    movsd   8(%rsi), %xmm0          # u[i]
    ucomisd 64(%rsi), %xmm0         # u[i] vs u[i+1]
    ja      .Lcompute
    movsd   %xmm8, (%rdx,%rcx,8)
    jmp     .Lnext
.Lcompute:
    movsd   88(%rsi), %xmm1         # P[i+1]
    subsd   -24(%rsi), %xmm1        # - P[i-1]
    andpd   c_abs(%rip), %xmm1      # d
    movsd   144(%rsi), %xmm2        # P[i+2]
    subsd   -80(%rsi), %xmm2        # - P[i-2]
    andpd   c_abs(%rip), %xmm2
    maxsd   c_tiny(%rip), %xmm2
    movapd  %xmm1, %xmm3
    divsd   %xmm2, %xmm3            # b
    movsd   40(%rsi), %xmm4         # gamma
    mulsd   32(%rsi), %xmm4         # gamma * P[i]
    divsd   %xmm4, %xmm1            # z
    movsd   c_085(%rip), %xmm5
    subsd   %xmm3, %xmm5
    divsd   c_010(%rip), %xmm5
    maxsd   %xmm7, %xmm5
    minsd   %xmm8, %xmm5            # t1
    movsd   c_075(%rip), %xmm6
    subsd   %xmm1, %xmm6
    divsd   c_050(%rip), %xmm6
    minsd   %xmm8, %xmm6            # t2
    maxsd   %xmm6, %xmm5
    minsd   %xmm8, %xmm5
    movsd   %xmm5, (%rdx,%rcx,8)
.Lnext:
    addq    $56, %rsi
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
c_abs:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
c_one:  .double 1.0
c_tiny: .double 1e-99
c_085:  .double 0.85
c_010:  .double 0.10
c_075:  .double 0.75
c_050:  .double 0.50
    .section .note.GNU-stack,"",@progbits
