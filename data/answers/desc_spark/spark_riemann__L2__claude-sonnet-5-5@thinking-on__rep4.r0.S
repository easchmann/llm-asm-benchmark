    .text
    .globl spark_riemann
    .type spark_riemann, @function

# Computes U (5 doubles at stack offset uo) and F (5 doubles at fo) for one state.
.macro STATE ptr, uo, fo
    vmovsd (\ptr), %xmm0
    vmovsd 8(\ptr), %xmm1
    vmovsd 16(\ptr), %xmm2
    vmovsd 24(\ptr), %xmm3
    vmovsd 32(\ptr), %xmm6
    vmovsd %xmm0, \uo(%rsp)
    vmulsd %xmm0, %xmm1, %xmm7
    vmovsd %xmm7, \uo+8(%rsp)
    vmulsd %xmm0, %xmm2, %xmm8
    vmovsd %xmm8, \uo+16(%rsp)
    vmulsd %xmm0, %xmm3, %xmm9
    vmovsd %xmm9, \uo+24(%rsp)
    vmulsd %xmm1, %xmm7, %xmm10
    vmulsd %xmm2, %xmm8, %xmm11
    vaddsd %xmm11, %xmm10, %xmm10
    vmulsd %xmm3, %xmm9, %xmm11
    vaddsd %xmm11, %xmm10, %xmm10
    vmulsd .LHALF(%rip), %xmm10, %xmm10
    vaddsd 48(\ptr), %xmm10, %xmm10
    vmovsd %xmm10, \uo+32(%rsp)
    vmovsd %xmm7, \fo(%rsp)
    vmulsd %xmm1, %xmm7, %xmm11
    vaddsd %xmm6, %xmm11, %xmm11
    vmovsd %xmm11, \fo+8(%rsp)
    vmulsd %xmm1, %xmm8, %xmm11
    vmovsd %xmm11, \fo+16(%rsp)
    vmulsd %xmm1, %xmm9, %xmm11
    vmovsd %xmm11, \fo+24(%rsp)
    vaddsd %xmm6, %xmm10, %xmm10
    vmulsd %xmm1, %xmm10, %xmm10
    vmovsd %xmm10, \fo+32(%rsp)
.endm

.macro COPY off
    vmovsd \off(%rsp), %xmm0
    vmovsd %xmm0, (%r9)
    vmovsd \off+8(%rsp), %xmm0
    vmovsd %xmm0, 8(%r9)
    vmovsd \off+16(%rsp), %xmm0
    vmovsd %xmm0, 16(%r9)
    vmovsd \off+24(%rsp), %xmm0
    vmovsd %xmm0, 24(%r9)
    vmovsd \off+32(%rsp), %xmm0
    vmovsd %xmm0, 32(%r9)
.endm

# Star-state flux. xmm10=q*, xmm12=p*
.macro STAR ptr, Sreg, areg, Nreg, ureg, uo, fo
    vsubsd %xmm10, \Sreg, %xmm13
    vdivsd %xmm13, \areg, %xmm14
    vsubsd \uo(%rsp), %xmm14, %xmm0
    vmulsd \Sreg, %xmm0, %xmm0
    vaddsd \fo(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, (%r9)
    vmulsd %xmm10, %xmm14, %xmm0
    vsubsd \uo+8(%rsp), %xmm0, %xmm0
    vmulsd \Sreg, %xmm0, %xmm0
    vaddsd \fo+8(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, 8(%r9)
    vmulsd 16(\ptr), %xmm14, %xmm0
    vsubsd \uo+16(%rsp), %xmm0, %xmm0
    vmulsd \Sreg, %xmm0, %xmm0
    vaddsd \fo+16(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, 16(%r9)
    vmulsd 24(\ptr), %xmm14, %xmm0
    vsubsd \uo+24(%rsp), %xmm0, %xmm0
    vmulsd \Sreg, %xmm0, %xmm0
    vaddsd \fo+24(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, 24(%r9)
    vmovsd \uo+32(%rsp), %xmm0
    vmulsd \Nreg, %xmm0, %xmm0
    vmulsd %xmm10, %xmm12, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd 32(\ptr), %xmm2
    vmulsd \ureg, %xmm2, %xmm2
    vsubsd %xmm2, %xmm0, %xmm0
    vdivsd %xmm13, %xmm0, %xmm0
    vsubsd \uo+32(%rsp), %xmm0, %xmm0
    vmulsd \Sreg, %xmm0, %xmm0
    vaddsd \fo+32(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, 32(%r9)
.endm

spark_riemann:
    movq 8(%rsp), %r9
    subq $168, %rsp
    leaq 1(%rdi), %r10
    vmovapd %xmm0, %xmm15
    leaq 56(%rsi), %rsi

.Lloop:
    # tiny checks
    vucomisd (%rdx), %xmm15
    ja .Lzero
    vucomisd 32(%rdx), %xmm15
    ja .Lzero
    vucomisd (%rsi), %xmm15
    ja .Lzero
    vucomisd 32(%rsi), %xmm15
    ja .Lzero

    # hybrid/shock flag
    xorl %r11d, %r11d
    testq %r8, %r8
    jz 1f
    movq (%rcx), %rax
    orq 8(%rcx), %rax
    setne %r11b
1:
    # wave speeds
    vmovsd 40(%rdx), %xmm0
    vmulsd 32(%rdx), %xmm0, %xmm0
    vdivsd (%rdx), %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd 40(%rsi), %xmm2
    vmulsd 32(%rsi), %xmm2, %xmm2
    vdivsd (%rsi), %xmm2, %xmm2
    vsqrtsd %xmm2, %xmm2, %xmm2
    vmovsd 8(%rdx), %xmm1
    vmovsd 8(%rsi), %xmm3
    vsubsd %xmm0, %xmm1, %xmm4
    vsubsd %xmm2, %xmm3, %xmm6
    vminsd %xmm6, %xmm4, %xmm4
    vaddsd %xmm0, %xmm1, %xmm5
    vaddsd %xmm2, %xmm3, %xmm7
    vmaxsd %xmm7, %xmm5, %xmm5

    STATE %rdx, 0, 40
    STATE %rsi, 80, 120

    testq %r11, %r11
    jnz .Lhlle

    # HLLC
    vxorpd %xmm11, %xmm11, %xmm11
    vucomisd %xmm11, %xmm4
    jae .Lcopyfl
    vmovsd 8(%rdx), %xmm1
    vmovsd 8(%rsi), %xmm3
    vsubsd %xmm1, %xmm4, %xmm6
    vsubsd %xmm3, %xmm5, %xmm7
    vmulsd (%rdx), %xmm6, %xmm8
    vmulsd (%rsi), %xmm7, %xmm9
    vmulsd %xmm9, %xmm3, %xmm10
    vmulsd %xmm8, %xmm1, %xmm11
    vsubsd %xmm11, %xmm10, %xmm10
    vaddsd 32(%rdx), %xmm10, %xmm10
    vsubsd 32(%rsi), %xmm10, %xmm10
    vsubsd %xmm8, %xmm9, %xmm11
    vdivsd %xmm11, %xmm10, %xmm10
    vsubsd %xmm1, %xmm10, %xmm12
    vmulsd %xmm8, %xmm12, %xmm12
    vaddsd 32(%rdx), %xmm12, %xmm12
    vxorpd %xmm11, %xmm11, %xmm11
    vucomisd %xmm11, %xmm10
    jae .Lstarl
    vucomisd %xmm11, %xmm5
    jae .Lstarr
    jmp .Lcopyfr

.Lstarl:
    STAR %rdx, %xmm4, %xmm8, %xmm6, %xmm1, 0, 40
    jmp .Lnext
.Lstarr:
    STAR %rsi, %xmm5, %xmm9, %xmm7, %xmm3, 80, 120
    jmp .Lnext

.Lhlle:
    vxorpd %xmm12, %xmm12, %xmm12
    vucomisd %xmm12, %xmm4
    ja .Lcopyfl
    vucomisd %xmm12, %xmm5
    jb .Lcopyfr
    vsubsd %xmm4, %xmm5, %xmm14
    vmulsd %xmm4, %xmm5, %xmm13
    xorl %eax, %eax
2:
    vmovsd 40(%rsp,%rax,8), %xmm0
    vmulsd %xmm5, %xmm0, %xmm0
    vmovsd 120(%rsp,%rax,8), %xmm1
    vmulsd %xmm4, %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd 80(%rsp,%rax,8), %xmm1
    vsubsd (%rsp,%rax,8), %xmm1, %xmm1
    vmulsd %xmm13, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vdivsd %xmm14, %xmm0, %xmm0
    vmovsd %xmm0, (%r9,%rax,8)
    incq %rax
    cmpq $5, %rax
    jb 2b
    jmp .Lnext

.Lcopyfl:
    COPY 40
    jmp .Lnext
.Lcopyfr:
    COPY 120
    jmp .Lnext

.Lzero:
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r9)
    vmovsd %xmm0, 8(%r9)
    vmovsd %xmm0, 16(%r9)
    vmovsd %xmm0, 24(%r9)
    vmovsd %xmm0, 32(%r9)

.Lnext:
    addq $56, %rdx
    addq $56, %rsi
    addq $8, %rcx
    addq $40, %r9
    decq %r10
    jnz .Lloop

    addq $168, %rsp
    ret

    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.LHALF:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
