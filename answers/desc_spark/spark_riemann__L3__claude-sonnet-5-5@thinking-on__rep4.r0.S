    .text
    .globl spark_riemann
    .type spark_riemann,@function

# stack scratch layout (after sub $208,%rsp)
# 0: tiny, UL=8, FL=56, UR=104, FR=152  (5 doubles each)

.macro STATE rho,u,v,w,p,E,U,F
    vmovsd \rho,\U(%rsp)
    vmulsd \u,\rho,%xmm13
    vmovsd %xmm13,\U+8(%rsp)
    vmulsd \v,\rho,%xmm0
    vmovsd %xmm0,\U+16(%rsp)
    vmulsd \w,\rho,%xmm0
    vmovsd %xmm0,\U+24(%rsp)
    vmovsd \E,\U+32(%rsp)
    vmovsd %xmm13,\F(%rsp)
    vmulsd \u,%xmm13,%xmm0
    vaddsd \p,%xmm0,%xmm0
    vmovsd %xmm0,\F+8(%rsp)
    vmulsd \v,%xmm13,%xmm0
    vmovsd %xmm0,\F+16(%rsp)
    vmulsd \w,%xmm13,%xmm0
    vmovsd %xmm0,\F+24(%rsp)
    vaddsd \p,\E,%xmm0
    vmulsd \u,%xmm0,%xmm0
    vmovsd %xmm0,\F+32(%rsp)
.endm

.macro COPY F
    vmovsd \F(%rsp),%xmm0
    vmovsd %xmm0,(%r9)
    vmovsd \F+8(%rsp),%xmm0
    vmovsd %xmm0,8(%r9)
    vmovsd \F+16(%rsp),%xmm0
    vmovsd %xmm0,16(%r9)
    vmovsd \F+24(%rsp),%xmm0
    vmovsd %xmm0,24(%r9)
    vmovsd \F+32(%rsp),%xmm0
    vmovsd %xmm0,32(%r9)
.endm

.macro HLLEK k
    vmulsd 56+\k(%rsp),%xmm6,%xmm0
    vmulsd 152+\k(%rsp),%xmm15,%xmm1
    vsubsd %xmm1,%xmm0,%xmm0
    vmovsd 104+\k(%rsp),%xmm2
    vsubsd 8+\k(%rsp),%xmm2,%xmm2
    vmulsd %xmm13,%xmm2,%xmm2
    vaddsd %xmm2,%xmm0,%xmm0
    vdivsd %xmm12,%xmm0,%xmm0
    vmovsd %xmm0,\k(%r9)
.endm

.macro FIN S,U,F,k
    vsubsd \U+\k(%rsp),%xmm4,%xmm4
    vmulsd \S,%xmm4,%xmm4
    vaddsd \F+\k(%rsp),%xmm4,%xmm4
    vmovsd %xmm4,\k(%r9)
.endm

.macro STAR S,rho,u,p,E,U,F
    vsubsd %xmm10,\S,%xmm0
    vsubsd \u,\S,%xmm3
    vdivsd %xmm0,%xmm3,%xmm3
    vmulsd %xmm3,\rho,%xmm13
    vmovapd %xmm13,%xmm4
    FIN \S,\U,\F,0
    vmulsd %xmm10,%xmm13,%xmm4
    FIN \S,\U,\F,8
    vmovsd \U+16(%rsp),%xmm4
    vmulsd %xmm3,%xmm4,%xmm4
    FIN \S,\U,\F,16
    vmovsd \U+24(%rsp),%xmm4
    vmulsd %xmm3,%xmm4,%xmm4
    FIN \S,\U,\F,24
    vmulsd %xmm10,%xmm11,%xmm4
    vmulsd \u,\p,%xmm13
    vsubsd %xmm13,%xmm4,%xmm4
    vdivsd %xmm0,%xmm4,%xmm4
    vmulsd %xmm3,\E,%xmm13
    vaddsd %xmm4,%xmm13,%xmm4
    FIN \S,\U,\F,32
.endm

spark_riemann:
    sub $208,%rsp
    movq 216(%rsp),%r9
    vmovsd %xmm0,(%rsp)
    mov %rcx,%rcx
    lea 1(%rdi),%r11
    add $56,%rsi
.Lloop:
    vmovsd (%rdx),%xmm1
    vmovsd 8(%rdx),%xmm2
    vmovsd 16(%rdx),%xmm3
    vmovsd 24(%rdx),%xmm4
    vmovsd 32(%rdx),%xmm5
    vmovsd (%rsi),%xmm8
    vmovsd 8(%rsi),%xmm9
    vmovsd 16(%rsi),%xmm10
    vmovsd 24(%rsi),%xmm11
    vmovsd 32(%rsi),%xmm12
    vmovsd (%rsp),%xmm0
    vxorpd %xmm15,%xmm15,%xmm15
    vcmpltsd %xmm0,%xmm1,%xmm6
    vcmpltsd %xmm1,%xmm15,%xmm7
    vandpd %xmm7,%xmm6,%xmm6
    vcmpltsd %xmm0,%xmm5,%xmm13
    vcmpltsd %xmm5,%xmm15,%xmm14
    vandpd %xmm14,%xmm13,%xmm13
    vorpd %xmm13,%xmm6,%xmm6
    vcmpltsd %xmm0,%xmm8,%xmm13
    vcmpltsd %xmm8,%xmm15,%xmm14
    vandpd %xmm14,%xmm13,%xmm13
    vorpd %xmm13,%xmm6,%xmm6
    vcmpltsd %xmm0,%xmm12,%xmm13
    vcmpltsd %xmm12,%xmm15,%xmm14
    vandpd %xmm14,%xmm13,%xmm13
    vorpd %xmm13,%xmm6,%xmm6
    vmovmskpd %xmm6,%eax
    test $1,%eax
    jnz .Lzero

    # left sound speed and energy
    vmulsd 40(%rdx),%xmm5,%xmm6
    vdivsd %xmm1,%xmm6,%xmm6
    vsqrtsd %xmm6,%xmm6,%xmm6
    vmulsd %xmm2,%xmm2,%xmm7
    vmulsd %xmm3,%xmm3,%xmm13
    vaddsd %xmm13,%xmm7,%xmm7
    vmulsd %xmm4,%xmm4,%xmm13
    vaddsd %xmm13,%xmm7,%xmm7
    vmulsd .Lhalf(%rip),%xmm1,%xmm13
    vmulsd %xmm7,%xmm13,%xmm7
    vaddsd 48(%rdx),%xmm7,%xmm7
    # right
    vmulsd 40(%rsi),%xmm12,%xmm13
    vdivsd %xmm8,%xmm13,%xmm13
    vsqrtsd %xmm13,%xmm13,%xmm13
    vmulsd %xmm9,%xmm9,%xmm14
    vmulsd %xmm10,%xmm10,%xmm0
    vaddsd %xmm0,%xmm14,%xmm14
    vmulsd %xmm11,%xmm11,%xmm0
    vaddsd %xmm0,%xmm14,%xmm14
    vmulsd .Lhalf(%rip),%xmm8,%xmm0
    vmulsd %xmm14,%xmm0,%xmm14
    vaddsd 48(%rsi),%xmm14,%xmm14
    # wave speeds
    vsubsd %xmm6,%xmm2,%xmm15
    vsubsd %xmm13,%xmm9,%xmm0
    vminsd %xmm0,%xmm15,%xmm15
    vaddsd %xmm6,%xmm2,%xmm6
    vaddsd %xmm13,%xmm9,%xmm13
    vmaxsd %xmm13,%xmm6,%xmm6

    STATE %xmm1,%xmm2,%xmm3,%xmm4,%xmm5,%xmm7,8,56
    STATE %xmm8,%xmm9,%xmm10,%xmm11,%xmm12,%xmm14,104,152

    test %r8,%r8
    jz .Lhllc
    mov (%rcx),%r10
    or 8(%rcx),%r10
    jz .Lhllc

    # HLLE
    vxorpd %xmm0,%xmm0,%xmm0
    vucomisd %xmm0,%xmm15
    ja .LcopyL
    vucomisd %xmm6,%xmm0
    ja .LcopyR
    vmulsd %xmm15,%xmm6,%xmm13
    vsubsd %xmm15,%xmm6,%xmm12
    HLLEK 0
    HLLEK 8
    HLLEK 16
    HLLEK 24
    HLLEK 32
    jmp .Lnext

.Lhllc:
    vxorpd %xmm0,%xmm0,%xmm0
    vucomisd %xmm0,%xmm15
    jae .LcopyL
    vsubsd %xmm2,%xmm15,%xmm3
    vsubsd %xmm9,%xmm6,%xmm4
    vmovsd 112(%rsp),%xmm10
    vmulsd %xmm4,%xmm10,%xmm10
    vmovsd 16(%rsp),%xmm11
    vmulsd %xmm3,%xmm11,%xmm11
    vsubsd %xmm11,%xmm10,%xmm10
    vaddsd %xmm5,%xmm10,%xmm10
    vsubsd %xmm12,%xmm10,%xmm10
    vmulsd %xmm4,%xmm8,%xmm0
    vmulsd %xmm3,%xmm1,%xmm13
    vsubsd %xmm13,%xmm0,%xmm0
    vdivsd %xmm0,%xmm10,%xmm10      # qs
    vmulsd %xmm3,%xmm1,%xmm0
    vsubsd %xmm2,%xmm10,%xmm13
    vmulsd %xmm13,%xmm0,%xmm0
    vaddsd %xmm5,%xmm0,%xmm11       # ps
    vxorpd %xmm0,%xmm0,%xmm0
    vucomisd %xmm0,%xmm10
    jae .LstarL
    vucomisd %xmm0,%xmm6
    jae .LstarR
    jmp .LcopyR
.LstarL:
    STAR %xmm15,%xmm1,%xmm2,%xmm5,%xmm7,8,56
    jmp .Lnext
.LstarR:
    STAR %xmm6,%xmm8,%xmm9,%xmm12,%xmm14,104,152
    jmp .Lnext
.LcopyL:
    COPY 56
    jmp .Lnext
.LcopyR:
    COPY 152
    jmp .Lnext
.Lzero:
    vxorpd %xmm0,%xmm0,%xmm0
    vmovsd %xmm0,(%r9)
    vmovsd %xmm0,8(%r9)
    vmovsd %xmm0,16(%r9)
    vmovsd %xmm0,24(%r9)
    vmovsd %xmm0,32(%r9)
.Lnext:
    add $56,%rsi
    add $56,%rdx
    add $8,%rcx
    add $40,%r9
    dec %r11
    jnz .Lloop
    add $208,%rsp
    ret

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5
    .section .note.GNU-stack,"",@progbits
