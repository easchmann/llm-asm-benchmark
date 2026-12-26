    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone
    leaq    112(%rsi), %r8
    vmovupd .Labsmask(%rip), %xmm8
    vmovsd  .Leta(%rip), %xmm9
    vmovsd  .C085(%rip), %xmm10
    vmovsd  .C075(%rip), %xmm11
    vsubsd  %xmm11, %xmm10, %xmm12      # 0.85-0.75
    vmovsd  .C025(%rip), %xmm13
    vsubsd  %xmm13, %xmm11, %xmm13      # 0.75-0.25
    vmovsd  .C1(%rip), %xmm14
    vxorpd  %xmm15, %xmm15, %xmm15
.Lloop:
    vmovsd  64(%r8), %xmm0              # u_{i+1}
    vmovsd  8(%r8), %xmm1               # u_i
    vmovapd %xmm14, %xmm7               # f = 1
    vucomisd %xmm0, %xmm1
    jbe     .Lstore
    vmovsd  88(%r8), %xmm2              # p_{i+1}
    vsubsd  -24(%r8), %xmm2, %xmm2
    vandpd  %xmm8, %xmm2, %xmm2         # dp
    vmovsd  144(%r8), %xmm3
    vsubsd  -80(%r8), %xmm3, %xmm3
    vandpd  %xmm8, %xmm3, %xmm3
    vmaxsd  %xmm3, %xmm9, %xmm3         # max(eta, |..|)
    vdivsd  %xmm3, %xmm2, %xmm3         # b
    vmovsd  40(%r8), %xmm4
    vmulsd  32(%r8), %xmm4, %xmm4       # gamma*p
    vdivsd  %xmm4, %xmm2, %xmm4         # Z
    vsubsd  %xmm3, %xmm10, %xmm3        # 0.85-b
    vdivsd  %xmm12, %xmm3, %xmm3
    vminsd  %xmm14, %xmm3, %xmm3
    vmaxsd  %xmm15, %xmm3, %xmm3        # a
    vsubsd  %xmm4, %xmm11, %xmm4        # 0.75-Z
    vdivsd  %xmm13, %xmm4, %xmm4
    vminsd  %xmm14, %xmm4, %xmm4
    vmaxsd  %xmm4, %xmm3, %xmm7         # f
.Lstore:
    vmovsd  %xmm7, (%rdx)
    addq    $56, %r8
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop
.Ldone:
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
.Leta:  .double 1e-99
.C085:  .double 0.85
.C075:  .double 0.75
.C025:  .double 0.25
.C1:    .double 1.0
    .section .note.GNU-stack,"",@progbits
