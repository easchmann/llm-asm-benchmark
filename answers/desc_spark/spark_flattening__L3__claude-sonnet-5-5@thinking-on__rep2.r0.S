    .text
    .globl spark_flattening
    .type spark_flattening, @function

    .macro VAL r
    vmovsd 88(\r), %xmm0
    vsubsd -24(\r), %xmm0, %xmm0
    vandpd %xmm10, %xmm0, %xmm0
    vmovsd 144(\r), %xmm1
    vsubsd -80(\r), %xmm1, %xmm1
    vandpd %xmm10, %xmm1, %xmm1
    vmaxsd %xmm13, %xmm1, %xmm1
    vdivsd %xmm1, %xmm0, %xmm1
    vsubsd %xmm1, %xmm14, %xmm2
    vdivsd %xmm8, %xmm2, %xmm2
    vmaxsd %xmm12, %xmm2, %xmm2
    vminsd %xmm11, %xmm2, %xmm2
    vmovsd 40(\r), %xmm3
    vmulsd 32(\r), %xmm3, %xmm3
    vdivsd %xmm3, %xmm0, %xmm0
    vsubsd %xmm0, %xmm15, %xmm0
    vdivsd %xmm9, %xmm0, %xmm0
    vminsd %xmm11, %xmm0, %xmm0
    vmaxsd %xmm2, %xmm0, %xmm0
    vmovsd -48(\r), %xmm3
    vucomisd 64(\r), %xmm3
    ja 1f
    vmovapd %xmm11, %xmm0
1:
    .endm

spark_flattening:
    testq %rdi, %rdi
    jle 9f
    vmovsd .Labs(%rip), %xmm10
    vmovsd .Lone(%rip), %xmm11
    vxorpd %xmm12, %xmm12, %xmm12
    vmovsd .Leps(%rip), %xmm13
    vmovsd .L085(%rip), %xmm14
    vmovsd .L075(%rip), %xmm15
    vmovsd .L025(%rip), %xmm9
    vsubsd %xmm9, %xmm15, %xmm9
    vmovsd .L075(%rip), %xmm8
    vmovsd .L085(%rip), %xmm7
    vsubsd %xmm8, %xmm7, %xmm8
    leaq 168(%rsi), %r9
    xorl %ecx, %ecx
2:
    leaq -56(%r9), %r10
    VAL %r10
    vmovapd %xmm0, %xmm4
    VAL %r9
    vminsd %xmm0, %xmm4, %xmm4
    leaq 56(%r9), %r10
    VAL %r10
    vminsd %xmm0, %xmm4, %xmm4
    vmovsd %xmm4, (%rdx,%rcx,8)
    addq $56, %r9
    incq %rcx
    cmpq %rdi, %rcx
    jl 2b
9:
    ret

    .section .rodata
    .align 8
.Labs: .quad 0x7fffffffffffffff
.Lone: .double 1.0
.Leps: .double 1e-99
.L085: .double 0.85
.L075: .double 0.75
.L025: .double 0.25
    .section .note.GNU-stack,"",@progbits
