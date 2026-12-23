    .text
    .globl spark_flattening
    .type spark_flattening, @function
spark_flattening:
    testq   %rdi, %rdi
    jle     .Ldone
    movsd   .Lc085(%rip), %xmm8
    movsd   .Lc075(%rip), %xmm13
    movsd   .Lc025(%rip), %xmm14
    movapd  %xmm8, %xmm9
    subsd   %xmm13, %xmm9          # 0.85 - 0.75
    subsd   %xmm14, %xmm13         # 0.75 - 0.25
    movapd  %xmm13, %xmm14         # xmm14 = 0.5
    movsd   .Lc075(%rip), %xmm13   # restore 0.75
    movupd  .Labsmask(%rip), %xmm10
    movsd   .Lc1e99(%rip), %xmm11
    movsd   .Lone(%rip), %xmm12
    xorpd   %xmm15, %xmm15
    leaq    112(%rsi), %rax        # cell i-1 address
    xorq    %rcx, %rcx
.Louter:
    movapd  %xmm12, %xmm7          # m = 1.0
    movq    %rax, %r8
    movl    $3, %r9d
.Linner:
    movsd   88(%r8), %xmm0
    subsd   -24(%r8), %xmm0
    andpd   %xmm10, %xmm0          # ad
    movsd   144(%r8), %xmm1
    subsd   -80(%r8), %xmm1
    andpd   %xmm10, %xmm1          # ad2
    maxsd   %xmm11, %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2           # beta
    movsd   40(%r8), %xmm3
    mulsd   32(%r8), %xmm3
    divsd   %xmm3, %xmm0           # z
    movapd  %xmm8, %xmm4
    subsd   %xmm2, %xmm4
    divsd   %xmm9, %xmm4
    minsd   %xmm12, %xmm4
    maxsd   %xmm15, %xmm4
    movsd   64(%r8), %xmm5
    ucomisd -48(%r8), %xmm5
    jae     .Lelse
    movapd  %xmm13, %xmm6
    subsd   %xmm0, %xmm6
    divsd   %xmm14, %xmm6
    minsd   %xmm12, %xmm6
    maxsd   %xmm6, %xmm4
    jmp     .Lmerge
.Lelse:
    movapd  %xmm12, %xmm4
.Lmerge:
    minsd   %xmm4, %xmm7
    addq    $56, %r8
    decl    %r9d
    jnz     .Linner
    movsd   %xmm7, (%rdx,%rcx,8)
    addq    $56, %rax
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Louter
.Ldone:
    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
.Lc085:  .double 0.85
.Lc075:  .double 0.75
.Lc025:  .double 0.25
.Lc1e99: .double 1e-99
.Lone:   .double 1.0
    .section .note.GNU-stack,"",@progbits
