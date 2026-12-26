    .text
    .globl spark_flattening
    .type spark_flattening, @function
spark_flattening:
    testq   %rdi, %rdi
    jle     .Ldone
    vmovq   .Labsmask(%rip), %xmm8
    vmovsd  .Lc1e99(%rip), %xmm9
    vmovsd  .Lc085(%rip), %xmm10
    vmovsd  .Lc075(%rip), %xmm12
    vsubsd  %xmm12, %xmm10, %xmm11      # 0.85 - 0.75
    vmovsd  .Lc025(%rip), %xmm13
    vsubsd  %xmm13, %xmm12, %xmm13      # 0.75 - 0.25
    vmovsd  .Lone(%rip), %xmm14
    vxorpd  %xmm15, %xmm15, %xmm15
    leaq    112(%rsi), %r8              # cell i-1 -> index i+2
    xorl    %ecx, %ecx
.Louter:
    vmovapd %xmm14, %xmm7               # m = 1.0
    movq    %r8, %r9
    movl    $3, %r10d
.Linner:
    vmovsd  88(%r9), %xmm0
    vsubsd  -24(%r9), %xmm0, %xmm0
    vandpd  %xmm8, %xmm0, %xmm0         # ad
    vmovsd  144(%r9), %xmm1
    vsubsd  -80(%r9), %xmm1, %xmm1
    vandpd  %xmm8, %xmm1, %xmm1         # ad2
    vmaxsd  %xmm9, %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm1         # beta
    vmovsd  40(%r9), %xmm2
    vmulsd  32(%r9), %xmm2, %xmm2
    vdivsd  %xmm2, %xmm0, %xmm2         # z
    vsubsd  %xmm1, %xmm10, %xmm1
    vdivsd  %xmm11, %xmm1, %xmm1
    vminsd  %xmm14, %xmm1, %xmm1
    vmaxsd  %xmm15, %xmm1, %xmm1        # f
    vsubsd  %xmm2, %xmm12, %xmm2
    vdivsd  %xmm13, %xmm2, %xmm2
    vminsd  %xmm14, %xmm2, %xmm2        # fz
    vmaxsd  %xmm2, %xmm1, %xmm2         # max(f,fz)
    vmovsd  64(%r9), %xmm3
    vucomisd -48(%r9), %xmm3
    jb      .Lkeep
    vmovapd %xmm14, %xmm2
.Lkeep:
    vminsd  %xmm2, %xmm7, %xmm7
    addq    $56, %r9
    decl    %r10d
    jnz     .Linner
    vmovsd  %xmm7, (%rdx,%rcx,8)
    addq    $56, %r8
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
    .quad 0
.Lc1e99:
    .double 1e-99
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Lc025:
    .double 0.25
.Lone:
    .double 1.0
    .section .note.GNU-stack,"",@progbits
