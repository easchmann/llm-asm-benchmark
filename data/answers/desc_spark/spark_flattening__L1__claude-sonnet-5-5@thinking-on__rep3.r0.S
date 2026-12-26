    .text
    .globl spark_flattening
    .type spark_flattening, @function
spark_flattening:
    testq   %rdi, %rdi
    jle     .Ldone
    movsd   .Lc085(%rip), %xmm8
    subsd   .Lc075(%rip), %xmm8      # 0.85 - 0.75
    movsd   .Labsmask(%rip), %xmm9
    movsd   .Lone(%rip), %xmm10
    xorpd   %xmm11, %xmm11
    xorq    %rcx, %rcx
    leaq    168(%rsi), %r10          # base of cell 0
.Lloop_i:
    leaq    -56(%r10), %r8           # cell i-1
    movapd  %xmm10, %xmm7            # m = 1
    movl    $3, %r9d
.Lloop_j:
    movsd   88(%r8), %xmm1
    subsd   -24(%r8), %xmm1
    andpd   %xmm9, %xmm1             # d1
    movsd   144(%r8), %xmm2
    subsd   -80(%r8), %xmm2
    andpd   %xmm9, %xmm2             # d2
    maxsd   .Leps(%rip), %xmm2
    movapd  %xmm1, %xmm3
    divsd   %xmm2, %xmm3             # beta
    movapd  %xmm8, %xmm0
    movsd   .Lc085(%rip), %xmm0
    subsd   %xmm3, %xmm0
    divsd   %xmm8, %xmm0
    minsd   %xmm10, %xmm0
    maxsd   %xmm11, %xmm0            # f
    movsd   64(%r8), %xmm4
    comisd  -48(%r8), %xmm4
    jb      .Lless
    movapd  %xmm10, %xmm0            # f = 1
    jmp     .Lmerge
.Lless:
    movsd   40(%r8), %xmm5
    mulsd   32(%r8), %xmm5
    divsd   %xmm5, %xmm1             # z
    movsd   .Lc075(%rip), %xmm6
    subsd   %xmm1, %xmm6
    divsd   .Lc05(%rip), %xmm6
    minsd   %xmm10, %xmm6
    maxsd   %xmm6, %xmm0
.Lmerge:
    minsd   %xmm0, %xmm7
    addq    $56, %r8
    decl    %r9d
    jnz     .Lloop_j
    movsd   %xmm7, (%rdx,%rcx,8)
    incq    %rcx
    addq    $56, %r10
    cmpq    %rdi, %rcx
    jl      .Lloop_i
.Ldone:
    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .align 8
.Lc085:    .double 0.85
.Lc075:    .double 0.75
.Lc05:     .double 0.5
.Lone:     .double 1.0
.Leps:     .double 1e-99
.Labsmask: .quad 0x7fffffffffffffff
    .section .note.GNU-stack,"",@progbits
