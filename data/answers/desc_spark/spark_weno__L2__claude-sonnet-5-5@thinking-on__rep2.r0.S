    .text
    .globl spark_weno
    .type spark_weno,@function
spark_weno:
    vmovsd %xmm0, -8(%rsp)
    vmovsd %xmm1, -16(%rsp)
    mov %rsi, %r10              # q pointer: cell i-2
    xor %r11, %r11              # output byte offset 56*i
.Lcell:
    xor %eax, %eax              # variable byte offset
.Lvar:
    vmovsd (%r10,%rax), %xmm2
    vmovsd 56(%r10,%rax), %xmm3
    vmovsd 112(%r10,%rax), %xmm4
    vmovsd 168(%r10,%rax), %xmm5
    vmovsd 224(%r10,%rax), %xmm6
    # beta1
    vaddsd %xmm3, %xmm3, %xmm8
    vaddsd %xmm4, %xmm2, %xmm9
    vsubsd %xmm8, %xmm9, %xmm9
    vmulsd %xmm9, %xmm9, %xmm9
    vmulsd k1312(%rip), %xmm9, %xmm9
    vaddsd %xmm8, %xmm8, %xmm10
    vaddsd %xmm4, %xmm4, %xmm11
    vaddsd %xmm4, %xmm11, %xmm11
    vsubsd %xmm10, %xmm2, %xmm10
    vaddsd %xmm11, %xmm10, %xmm10
    vmulsd %xmm10, %xmm10, %xmm10
    vmulsd kq(%rip), %xmm10, %xmm10
    vaddsd %xmm10, %xmm9, %xmm7
    # beta3
    vaddsd %xmm5, %xmm5, %xmm8
    vaddsd %xmm6, %xmm4, %xmm9
    vsubsd %xmm8, %xmm9, %xmm9
    vmulsd %xmm9, %xmm9, %xmm9
    vmulsd k1312(%rip), %xmm9, %xmm9
    vaddsd %xmm8, %xmm8, %xmm10
    vaddsd %xmm4, %xmm4, %xmm11
    vaddsd %xmm4, %xmm11, %xmm11
    vsubsd %xmm10, %xmm11, %xmm10
    vaddsd %xmm6, %xmm10, %xmm10
    vmulsd %xmm10, %xmm10, %xmm10
    vmulsd kq(%rip), %xmm10, %xmm10
    vaddsd %xmm10, %xmm9, %xmm12
    # beta2
    vaddsd %xmm4, %xmm4, %xmm8
    vaddsd %xmm5, %xmm3, %xmm9
    vsubsd %xmm8, %xmm9, %xmm9
    vmulsd %xmm9, %xmm9, %xmm9
    vmulsd k1312(%rip), %xmm9, %xmm9
    vsubsd %xmm5, %xmm3, %xmm10
    vmulsd %xmm10, %xmm10, %xmm10
    vmulsd kq(%rip), %xmm10, %xmm10
    vaddsd %xmm10, %xmm9, %xmm13
    # tau
    vsubsd %xmm12, %xmm7, %xmm8
    vandpd kabs(%rip), %xmm8, %xmm8
    vaddsd keps(%rip), %xmm7, %xmm9
    vdivsd %xmm9, %xmm8, %xmm9
    vaddsd kone(%rip), %xmm9, %xmm9          # r1
    vaddsd keps(%rip), %xmm13, %xmm10
    vdivsd %xmm10, %xmm8, %xmm10
    vaddsd kone(%rip), %xmm10, %xmm10        # r2
    vaddsd keps(%rip), %xmm12, %xmm11
    vdivsd %xmm11, %xmm8, %xmm11
    vaddsd kone(%rip), %xmm11, %xmm11        # r3
    # plus: sum
    vmulsd k01(%rip), %xmm9, %xmm8
    vmulsd k06(%rip), %xmm10, %xmm14
    vaddsd %xmm14, %xmm8, %xmm8
    vmulsd k03(%rip), %xmm11, %xmm14
    vaddsd %xmm14, %xmm8, %xmm8
    # P1
    vmulsd k13(%rip), %xmm2, %xmm14
    vmulsd k76(%rip), %xmm3, %xmm15
    vsubsd %xmm15, %xmm14, %xmm14
    vmulsd k116(%rip), %xmm4, %xmm15
    vaddsd %xmm15, %xmm14, %xmm14
    vmulsd %xmm9, %xmm14, %xmm14
    vmulsd k01(%rip), %xmm14, %xmm7
    # P2
    vmulsd k56(%rip), %xmm4, %xmm14
    vmulsd k16(%rip), %xmm3, %xmm15
    vsubsd %xmm15, %xmm14, %xmm14
    vmulsd k13(%rip), %xmm5, %xmm15
    vaddsd %xmm15, %xmm14, %xmm14
    vmulsd %xmm10, %xmm14, %xmm14
    vmulsd k06(%rip), %xmm14, %xmm14
    vaddsd %xmm14, %xmm7, %xmm7
    # P3
    vmulsd k13(%rip), %xmm4, %xmm14
    vmulsd k56(%rip), %xmm5, %xmm15
    vaddsd %xmm15, %xmm14, %xmm14
    vmulsd k16(%rip), %xmm6, %xmm15
    vsubsd %xmm15, %xmm14, %xmm14
    vmulsd %xmm11, %xmm14, %xmm14
    vmulsd k03(%rip), %xmm14, %xmm14
    vaddsd %xmm14, %xmm7, %xmm7
    vdivsd %xmm8, %xmm7, %xmm7
    # flat blend
    vmovsd (%rdx), %xmm13
    vmovsd kone(%rip), %xmm12
    vsubsd %xmm13, %xmm12, %xmm12
    vmulsd %xmm13, %xmm7, %xmm7
    vmulsd %xmm4, %xmm12, %xmm14
    vaddsd %xmm14, %xmm7, %xmm7              # u+
    # minus: sum
    vmulsd k03(%rip), %xmm9, %xmm8
    vmulsd k06(%rip), %xmm10, %xmm14
    vaddsd %xmm14, %xmm8, %xmm8
    vmulsd k01(%rip), %xmm11, %xmm14
    vaddsd %xmm14, %xmm8, %xmm8
    # M1
    vmulsd k56(%rip), %xmm3, %xmm14
    vmulsd k16(%rip), %xmm2, %xmm15
    vsubsd %xmm15, %xmm14, %xmm14
    vmulsd k13(%rip), %xmm4, %xmm15
    vaddsd %xmm15, %xmm14, %xmm14
    vmulsd %xmm9, %xmm14, %xmm14
    vmulsd k03(%rip), %xmm14, %xmm0
    # M2
    vmulsd k13(%rip), %xmm3, %xmm14
    vmulsd k56(%rip), %xmm4, %xmm15
    vaddsd %xmm15, %xmm14, %xmm14
    vmulsd k16(%rip), %xmm5, %xmm15
    vsubsd %xmm15, %xmm14, %xmm14
    vmulsd %xmm10, %xmm14, %xmm14
    vmulsd k06(%rip), %xmm14, %xmm14
    vaddsd %xmm14, %xmm0, %xmm0
    # M3
    vmulsd k116(%rip), %xmm4, %xmm14
    vmulsd k76(%rip), %xmm5, %xmm15
    vsubsd %xmm15, %xmm14, %xmm14
    vmulsd k13(%rip), %xmm6, %xmm15
    vaddsd %xmm15, %xmm14, %xmm14
    vmulsd %xmm11, %xmm14, %xmm14
    vmulsd k01(%rip), %xmm14, %xmm14
    vaddsd %xmm14, %xmm0, %xmm0
    vdivsd %xmm8, %xmm0, %xmm0
    vmulsd %xmm13, %xmm0, %xmm0
    vmulsd %xmm4, %xmm12, %xmm14
    vaddsd %xmm14, %xmm0, %xmm0              # u-
    # monotonicity check
    vsubsd %xmm4, %xmm7, %xmm14
    vsubsd %xmm0, %xmm4, %xmm15
    vmulsd %xmm15, %xmm14, %xmm15
    vxorpd %xmm1, %xmm1, %xmm1
    vcomisd %xmm1, %xmm15
    ja .Lkeep
    vmovapd %xmm4, %xmm7
    vmovapd %xmm4, %xmm0
.Lkeep:
    cmp $0, %rax
    jne .Lnotrho
    vmovsd -8(%rsp), %xmm1
    vmaxsd %xmm7, %xmm1, %xmm7
    vmaxsd %xmm0, %xmm1, %xmm0
    jmp .Lstore
.Lnotrho:
    cmp $32, %rax
    jne .Lstore
    vmovsd -16(%rsp), %xmm1
    vmaxsd %xmm7, %xmm1, %xmm7
    vmaxsd %xmm0, %xmm1, %xmm0
.Lstore:
    lea (%r11,%rax), %r9
    vmovsd %xmm7, (%r8,%r9)
    vmovsd %xmm0, (%rcx,%r9)
    add $8, %rax
    cmp $56, %rax
    jb .Lvar
    add $56, %r10
    add $56, %r11
    add $8, %rdx
    dec %rdi
    jnz .Lcell
    ret
    .size spark_weno,.-spark_weno

    .section .rodata
    .p2align 4
kabs:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
k1312: .double 1.0833333333333333
kq:    .double 0.25
k13:   .double 0.33333333333333331
k76:   .double 1.1666666666666667
k116:  .double 1.8333333333333333
k56:   .double 0.83333333333333337
k16:   .double 0.16666666666666666
k01:   .double 0.1
k06:   .double 0.6
k03:   .double 0.3
keps:  .double 1e-36
kone:  .double 1.0
    .section .note.GNU-stack,"",@progbits
