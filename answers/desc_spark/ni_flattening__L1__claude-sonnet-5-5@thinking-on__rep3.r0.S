    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone
    leaq    112(%rsi), %rax          # pointer to cell 0
    xorq    %rcx, %rcx
    movsd   .Lone(%rip), %xmm15
    movapd  .Labs(%rip), %xmm14
.Lloop:
    movsd   88(%rax), %xmm0
    subsd   -24(%rax), %xmm0
    andpd   %xmm14, %xmm0            # d1
    movsd   144(%rax), %xmm1
    subsd   -80(%rax), %xmm1
    andpd   %xmm14, %xmm1            # d2
    maxsd   .Ltiny(%rip), %xmm1      # max(d2, 1e-99)
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2             # b
    movsd   .L085(%rip), %xmm3
    subsd   %xmm2, %xmm3
    divsd   .L010(%rip), %xmm3
    minsd   %xmm15, %xmm3
    xorpd   %xmm8, %xmm8
    maxsd   %xmm8, %xmm3             # a
    movsd   64(%rax), %xmm4          # u[i+1]
    movsd   8(%rax), %xmm5           # u[i]
    ucomisd %xmm5, %xmm4
    jae     .Lone_out
    movsd   40(%rax), %xmm6
    mulsd   32(%rax), %xmm6          # gamma*p
    movapd  %xmm0, %xmm7
    divsd   %xmm6, %xmm7             # z
    movsd   .L075(%rip), %xmm6
    subsd   %xmm7, %xmm6
    divsd   .L050(%rip), %xmm6
    minsd   %xmm15, %xmm6
    maxsd   %xmm3, %xmm6
    minsd   %xmm15, %xmm6
    movsd   %xmm6, (%rdx,%rcx,8)
    jmp     .Lnext
.Lone_out:
    movsd   %xmm15, (%rdx,%rcx,8)
.Lnext:
    addq    $56, %rax
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop
.Ldone:
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .balign 16
.Labs:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .balign 8
.Lone:  .double 1.0
.Ltiny: .double 1e-99
.L085:  .double 0.85
.L010:  .double 0.10
.L075:  .double 0.75
.L050:  .double 0.50
    .section .note.GNU-stack,"",@progbits
