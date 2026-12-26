    .text
    .globl spark_riemann
    .type spark_riemann,@function

    .macro tinychk val
    vmovsd \val,%xmm1
    vcmpltsd %xmm15,%xmm1,%xmm2
    vcmpltsd %xmm1,%xmm14,%xmm3
    vandpd %xmm3,%xmm2,%xmm2
    vorpd %xmm2,%xmm0,%xmm0
    .endm

    .macro comp ptr, uo, fo
    vmovsd (\ptr),%xmm0
    vmovsd 8(\ptr),%xmm1
    vmovsd 16(\ptr),%xmm2
    vmovsd 24(\ptr),%xmm3
    vmovsd 32(\ptr),%xmm4
    vmulsd %xmm1,%xmm1,%xmm5
    vmulsd %xmm2,%xmm2,%xmm6
    vaddsd %xmm6,%xmm5,%xmm5
    vmulsd %xmm3,%xmm3,%xmm6
    vaddsd %xmm6,%xmm5,%xmm5
    vmulsd %xmm0,%xmm13,%xmm6
    vmulsd %xmm5,%xmm6,%xmm6
    vaddsd 48(\ptr),%xmm6,%xmm6
    vmulsd %xmm1,%xmm0,%xmm7
    vmulsd %xmm2,%xmm0,%xmm10
    vmulsd %xmm3,%xmm0,%xmm11
    vmovsd %xmm0,\uo(%rsp)
    vmovsd %xmm7,\uo+8(%rsp)
    vmovsd %xmm10,\uo+16(%rsp)
    vmovsd %xmm11,\uo+24(%rsp)
    vmovsd %xmm6,\uo+32(%rsp)
    vmovsd %xmm7,\fo(%rsp)
    vmulsd %xmm1,%xmm7,%xmm12
    vaddsd %xmm4,%xmm12,%xmm12
    vmovsd %xmm12,\fo+8(%rsp)
    vmulsd %xmm2,%xmm7,%xmm12
    vmovsd %xmm12,\fo+16(%rsp)
    vmulsd %xmm3,%xmm7,%xmm12
    vmovsd %xmm12,\fo+24(%rsp)
    vaddsd %xmm4,%xmm6,%xmm12
    vmulsd %xmm1,%xmm12,%xmm12
    vmovsd %xmm12,\fo+32(%rsp)
    .endm

    .macro copyF off
    .irp k,0,8,16,24,32
    vmovsd \off+\k(%rsp),%xmm0
    vmovsd %xmm0,\k(%r9)
    .endr
    .endm

    .macro fcomp k
    vsubsd \k(%r11),%xmm0,%xmm1
    vmulsd %xmm7,%xmm1,%xmm1
    vaddsd 80+\k(%r11),%xmm1,%xmm1
    vmovsd %xmm1,\k(%r9)
    .endm

spark_riemann:
    sub $168,%rsp
    vmovapd %xmm0,%xmm15
    vxorpd %xmm14,%xmm14,%xmm14
    mov $0x3fe0000000000000,%rax
    vmovq %rax,%xmm13
    lea 1(%rdi),%rax
    add $56,%rsi
.Lloop:
    # tiny check
    vxorpd %xmm0,%xmm0,%xmm0
    tinychk (%rdx)
    tinychk (%rsi)
    tinychk 32(%rdx)
    tinychk 32(%rsi)
    vmovmskpd %xmm0,%r10d
    test $1,%r10d
    jz .Lnotiny
    vmovsd %xmm14,(%r9)
    vmovsd %xmm14,8(%r9)
    vmovsd %xmm14,16(%r9)
    vmovsd %xmm14,24(%r9)
    vmovsd %xmm14,32(%r9)
    jmp .Lnext
.Lnotiny:
    vmovsd 40(%rdx),%xmm0
    vmulsd 32(%rdx),%xmm0,%xmm0
    vdivsd (%rdx),%xmm0,%xmm0
    vsqrtsd %xmm0,%xmm0,%xmm0
    vmovsd 8(%rdx),%xmm1
    vsubsd %xmm0,%xmm1,%xmm2
    vaddsd %xmm0,%xmm1,%xmm3
    vmovsd 40(%rsi),%xmm4
    vmulsd 32(%rsi),%xmm4,%xmm4
    vdivsd (%rsi),%xmm4,%xmm4
    vsqrtsd %xmm4,%xmm4,%xmm4
    vmovsd 8(%rsi),%xmm5
    vsubsd %xmm4,%xmm5,%xmm6
    vaddsd %xmm4,%xmm5,%xmm7
    vminsd %xmm6,%xmm2,%xmm8
    vmaxsd %xmm7,%xmm3,%xmm9
    comp %rdx, 0, 80
    comp %rsi, 40, 120
    test %r8,%r8
    jz .Lhllc
    mov (%rcx),%r10
    or 8(%rcx),%r10
    jz .Lhllc
    # HLLE
    vucomisd %xmm14,%xmm8
    ja .LcopyL
    vucomisd %xmm14,%xmm9
    jb .LcopyR
    vmulsd %xmm8,%xmm9,%xmm10
    vsubsd %xmm8,%xmm9,%xmm11
    xor %r10d,%r10d
.Lhl:
    vmovsd 80(%rsp,%r10),%xmm0
    vmulsd %xmm9,%xmm0,%xmm0
    vmovsd 120(%rsp,%r10),%xmm1
    vmulsd %xmm8,%xmm1,%xmm1
    vsubsd %xmm1,%xmm0,%xmm0
    vmovsd 40(%rsp,%r10),%xmm2
    vsubsd (%rsp,%r10),%xmm2,%xmm2
    vmulsd %xmm10,%xmm2,%xmm2
    vaddsd %xmm2,%xmm0,%xmm0
    vdivsd %xmm11,%xmm0,%xmm0
    vmovsd %xmm0,(%r9,%r10)
    add $8,%r10
    cmp $40,%r10
    jb .Lhl
    jmp .Lnext
.Lhllc:
    vucomisd %xmm14,%xmm8
    jae .LcopyL
    vsubsd 8(%rsi),%xmm9,%xmm0
    vsubsd 8(%rdx),%xmm8,%xmm1
    vmulsd (%rdx),%xmm1,%xmm2
    vmulsd (%rsi),%xmm0,%xmm3
    vsubsd %xmm2,%xmm3,%xmm4
    vmovsd (%rsi),%xmm5
    vmulsd 8(%rsi),%xmm5,%xmm5
    vmulsd %xmm0,%xmm5,%xmm5
    vmovsd (%rdx),%xmm6
    vmulsd 8(%rdx),%xmm6,%xmm6
    vmulsd %xmm1,%xmm6,%xmm6
    vsubsd %xmm6,%xmm5,%xmm5
    vaddsd 32(%rdx),%xmm5,%xmm5
    vsubsd 32(%rsi),%xmm5,%xmm5
    vdivsd %xmm4,%xmm5,%xmm5          # qs
    vsubsd 8(%rdx),%xmm5,%xmm6
    vmulsd %xmm2,%xmm6,%xmm6
    vaddsd 32(%rdx),%xmm6,%xmm6       # ps
    vucomisd %xmm14,%xmm5
    jae .LuseL
    vucomisd %xmm14,%xmm9
    jae .LuseR
    jmp .LcopyR
.LuseL:
    mov %rdx,%r10
    mov %rsp,%r11
    vmovapd %xmm8,%xmm7
    jmp .Lstar
.LuseR:
    mov %rsi,%r10
    lea 40(%rsp),%r11
    vmovapd %xmm9,%xmm7
.Lstar:
    vsubsd %xmm5,%xmm7,%xmm10         # d
    vsubsd 8(%r10),%xmm7,%xmm11       # S-u
    vmovsd (%r10),%xmm0
    vmulsd %xmm11,%xmm0,%xmm0
    vdivsd %xmm10,%xmm0,%xmm0
    fcomp 0
    vmulsd %xmm5,%xmm0,%xmm0
    fcomp 8
    vmovsd (%r10),%xmm0
    vmulsd 16(%r10),%xmm0,%xmm0
    vmulsd %xmm11,%xmm0,%xmm0
    vdivsd %xmm10,%xmm0,%xmm0
    fcomp 16
    vmovsd (%r10),%xmm0
    vmulsd 24(%r10),%xmm0,%xmm0
    vmulsd %xmm11,%xmm0,%xmm0
    vdivsd %xmm10,%xmm0,%xmm0
    fcomp 24
    vmovsd 32(%r11),%xmm0
    vmulsd %xmm11,%xmm0,%xmm0
    vdivsd %xmm10,%xmm0,%xmm0
    vmulsd %xmm5,%xmm6,%xmm1
    vmovsd 32(%r10),%xmm2
    vmulsd 8(%r10),%xmm2,%xmm2
    vsubsd %xmm2,%xmm1,%xmm1
    vdivsd %xmm10,%xmm1,%xmm1
    vaddsd %xmm1,%xmm0,%xmm0
    fcomp 32
    jmp .Lnext
.LcopyL:
    copyF 80
    jmp .Lnext
.LcopyR:
    copyF 120
.Lnext:
    add $56,%rsi
    add $56,%rdx
    add $8,%rcx
    add $40,%r9
    dec %rax
    jnz .Lloop
    add $168,%rsp
    ret
    .size spark_riemann,.-spark_riemann
    .section .note.GNU-stack,"",@progbits
