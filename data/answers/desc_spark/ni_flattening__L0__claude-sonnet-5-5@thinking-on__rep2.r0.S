    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone
    leaq    112(%rsi), %r8
    xorl    %ecx, %ecx
.Lloop:
    movsd   88(%r8), %xmm0
    subsd   -24(%r8), %xmm0
    andpd   .Labsmask(%rip), %xmm0
    movsd   144(%r8), %xmm1
    subsd   -80(%r8), %xmm1
    andpd   .Labsmask(%rip), %xmm1
    maxsd   .Ctiny(%rip), %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2            # b
    movsd   40(%r8), %xmm3
    mulsd   32(%r8), %xmm3
    divsd   %xmm3, %xmm0            # z
    movsd   .C085(%rip), %xmm4
    subsd   %xmm2, %xmm4
    divsd   .C010(%rip), %xmm4
    minsd   .Cone(%rip), %xmm4
    maxsd   .Czero(%rip), %xmm4     # a
    movsd   .Cone(%rip), %xmm5
    movsd   64(%r8), %xmm6
    ucomisd 8(%r8), %xmm6
    jae     .Lstore
    movsd   .C075(%rip), %xmm7
    subsd   %xmm0, %xmm7
    divsd   .C05(%rip), %xmm7
    minsd   .Cone(%rip), %xmm7      # fz
    movapd  %xmm4, %xmm5
    maxsd   %xmm7, %xmm5
    minsd   .Cone(%rip), %xmm5
.Lstore:
    movsd   %xmm5, (%rdx,%rcx,8)
    addq    $56, %r8
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop
.Ldone:
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
.Ctiny: .double 1e-99
.C085:  .double 0.85
.C010:  .double 0.10
.C075:  .double 0.75
.C05:   .double 0.50
.Cone:  .double 1.0
.Czero: .double 0.0
    .section .note.GNU-stack,"",@progbits
