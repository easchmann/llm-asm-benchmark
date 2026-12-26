    .text
    .globl ni_faceflux
    .type ni_faceflux, @function

    .equ TINY, 112
    .equ SD,   120
    .equ SP_,  128
    .equ CV,   136
    .equ FR,   144
    .equ FV,   200
    .equ OMF,  208
    .equ SLo,  216
    .equ SRo,  224
    .equ QS,   248
    .equ PS,   256
    .equ FLa,  280
    .equ ULa,  320
    .equ FRa,  360
    .equ URa,  400
    .equ WA,   440
    .equ WB,   480
    .equ FDUM, 520

/* compute U (5) and F (5) of a state stored at B(R) */
    .macro STATE B, R, Fo, Uo
    vmovsd \B+0(\R),%xmm0
    vmovsd \B+8(\R),%xmm1
    vmovsd \B+16(\R),%xmm2
    vmovsd \B+24(\R),%xmm3
    vmovsd \B+32(\R),%xmm4
    vmovsd \B+48(\R),%xmm5
    vmulsd %xmm1,%xmm1,%xmm6
    vmulsd %xmm2,%xmm2,%xmm7
    vaddsd %xmm7,%xmm6,%xmm6
    vmulsd %xmm3,%xmm3,%xmm7
    vaddsd %xmm7,%xmm6,%xmm6
    vmulsd KHALF(%rip),%xmm0,%xmm7
    vmulsd %xmm6,%xmm7,%xmm7
    vaddsd %xmm5,%xmm7,%xmm7
    vmulsd %xmm1,%xmm0,%xmm8
    vmulsd %xmm2,%xmm0,%xmm9
    vmulsd %xmm3,%xmm0,%xmm10
    vmovsd %xmm0,\Uo+0(%rsp)
    vmovsd %xmm8,\Uo+8(%rsp)
    vmovsd %xmm9,\Uo+16(%rsp)
    vmovsd %xmm10,\Uo+24(%rsp)
    vmovsd %xmm7,\Uo+32(%rsp)
    vmovsd %xmm8,\Fo+0(%rsp)
    vmulsd %xmm1,%xmm8,%xmm11
    vaddsd %xmm4,%xmm11,%xmm11
    vmovsd %xmm11,\Fo+8(%rsp)
    vmulsd %xmm2,%xmm8,%xmm11
    vmovsd %xmm11,\Fo+16(%rsp)
    vmulsd %xmm3,%xmm8,%xmm11
    vmovsd %xmm11,\Fo+24(%rsp)
    vaddsd %xmm4,%xmm7,%xmm11
    vmulsd %xmm1,%xmm11,%xmm11
    vmovsd %xmm11,\Fo+32(%rsp)
    .endm

    .macro COPY S, D
    .irp k,0,8,16,24,32
    vmovsd \S+\k(%rsp),%xmm0
    vmovsd %xmm0,\D+\k(%rsp)
    .endr
    .endm

/* F + S (U* - U) for state at B(%rsp) */
    .macro STAR B, Fo, Uo, So
    vmovsd \B+0(%rsp),%xmm0
    vmovsd \B+8(%rsp),%xmm1
    vmovsd \B+16(%rsp),%xmm2
    vmovsd \B+24(%rsp),%xmm3
    vmovsd \B+32(%rsp),%xmm4
    vmovsd \So(%rsp),%xmm5
    vsubsd %xmm1,%xmm5,%xmm6
    vmovsd QS(%rsp),%xmm8
    vsubsd %xmm8,%xmm5,%xmm7
    vmulsd %xmm6,%xmm0,%xmm9
    vdivsd %xmm7,%xmm9,%xmm9
    vsubsd \Uo+0(%rsp),%xmm9,%xmm10
    vmulsd %xmm5,%xmm10,%xmm10
    vaddsd \Fo+0(%rsp),%xmm10,%xmm10
    vmovsd %xmm10,FR+0(%rsp)
    vmulsd %xmm8,%xmm9,%xmm10
    vsubsd \Uo+8(%rsp),%xmm10,%xmm10
    vmulsd %xmm5,%xmm10,%xmm10
    vaddsd \Fo+8(%rsp),%xmm10,%xmm10
    vmovsd %xmm10,FR+8(%rsp)
    vmulsd %xmm2,%xmm0,%xmm10
    vmulsd %xmm6,%xmm10,%xmm10
    vdivsd %xmm7,%xmm10,%xmm10
    vsubsd \Uo+16(%rsp),%xmm10,%xmm10
    vmulsd %xmm5,%xmm10,%xmm10
    vaddsd \Fo+16(%rsp),%xmm10,%xmm10
    vmovsd %xmm10,FR+16(%rsp)
    vmulsd %xmm3,%xmm0,%xmm10
    vmulsd %xmm6,%xmm10,%xmm10
    vdivsd %xmm7,%xmm10,%xmm10
    vsubsd \Uo+24(%rsp),%xmm10,%xmm10
    vmulsd %xmm5,%xmm10,%xmm10
    vaddsd \Fo+24(%rsp),%xmm10,%xmm10
    vmovsd %xmm10,FR+24(%rsp)
    vmovsd \Uo+32(%rsp),%xmm11
    vmulsd %xmm6,%xmm11,%xmm10
    vmovsd PS(%rsp),%xmm12
    vmulsd %xmm8,%xmm12,%xmm12
    vaddsd %xmm12,%xmm10,%xmm10
    vmulsd %xmm1,%xmm4,%xmm12
    vsubsd %xmm12,%xmm10,%xmm10
    vdivsd %xmm7,%xmm10,%xmm10
    vsubsd %xmm11,%xmm10,%xmm10
    vmulsd %xmm5,%xmm10,%xmm10
    vaddsd \Fo+32(%rsp),%xmm10,%xmm10
    vmovsd %xmm10,FR+32(%rsp)
    .endm

ni_faceflux:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $568,%rsp
    movq %rdi,%r12
    movq %rsi,%r13
    movq %rdx,%r14
    movq %rcx,%r15
    movq %r8,%rbp
    vmovsd %xmm0,TINY(%rsp)
    vmovsd %xmm1,SD(%rsp)
    vmovsd %xmm2,SP_(%rsp)
    vmovsd %xmm3,CV(%rsp)
    xorl %ebx,%ebx
    leaq 112(%r13),%r9

.Lface:
    xorl %r11d,%r11d
    movq %r9,%rsi
    movq %rsp,%r10
.Lcell:
    /* flattening for cell at rsi */
    vmovsd 88(%rsi),%xmm0
    vsubsd -24(%rsi),%xmm0,%xmm0
    vandpd KABS(%rip),%xmm0,%xmm0
    vmovsd 144(%rsi),%xmm1
    vsubsd -80(%rsi),%xmm1,%xmm1
    vandpd KABS(%rip),%xmm1,%xmm1
    vmaxsd KETA(%rip),%xmm1,%xmm1
    vdivsd %xmm1,%xmm0,%xmm2
    vmovsd K085(%rip),%xmm3
    vsubsd %xmm2,%xmm3,%xmm3
    vmovsd K085(%rip),%xmm4
    vsubsd K075(%rip),%xmm4,%xmm4
    vdivsd %xmm4,%xmm3,%xmm3
    vminsd K1(%rip),%xmm3,%xmm3
    vxorpd %xmm5,%xmm5,%xmm5
    vmaxsd %xmm5,%xmm3,%xmm3
    vmovsd 40(%rsi),%xmm6
    vmulsd 32(%rsi),%xmm6,%xmm6
    vdivsd %xmm6,%xmm0,%xmm6
    vmovsd K075(%rip),%xmm7
    vsubsd %xmm6,%xmm7,%xmm7
    vmovsd K075(%rip),%xmm8
    vsubsd K025(%rip),%xmm8,%xmm8
    vdivsd %xmm8,%xmm7,%xmm7
    vminsd K1(%rip),%xmm7,%xmm7
    vmaxsd %xmm7,%xmm3,%xmm3
    vmovsd 64(%rsi),%xmm9
    vmovsd 8(%rsi),%xmm10
    vucomisd %xmm9,%xmm10
    ja .Lkeepf
    vmovsd K1(%rip),%xmm3
.Lkeepf:
    vmovsd %xmm3,FV(%rsp)
    vmovsd K1(%rip),%xmm4
    vsubsd %xmm3,%xmm4,%xmm4
    vmovsd %xmm4,OMF(%rsp)
    xorl %eax,%eax
.Lvar:
    vmovsd -112(%rsi,%rax,8),%xmm0
    vmovsd -56(%rsi,%rax,8),%xmm1
    vmovsd (%rsi,%rax,8),%xmm2
    vmovsd 56(%rsi,%rax,8),%xmm3
    vmovsd 112(%rsi,%rax,8),%xmm4
    /* beta1 */
    vaddsd %xmm1,%xmm1,%xmm5
    vsubsd %xmm5,%xmm0,%xmm6
    vaddsd %xmm2,%xmm6,%xmm6
    vmulsd %xmm6,%xmm6,%xmm6
    vmulsd K1312(%rip),%xmm6,%xmm6
    vaddsd %xmm5,%xmm5,%xmm7
    vsubsd %xmm7,%xmm0,%xmm8
    vaddsd %xmm2,%xmm2,%xmm12
    vaddsd %xmm2,%xmm12,%xmm12
    vaddsd %xmm12,%xmm8,%xmm8
    vmulsd %xmm8,%xmm8,%xmm8
    vmulsd K025(%rip),%xmm8,%xmm8
    vaddsd %xmm8,%xmm6,%xmm9
    /* beta2 */
    vaddsd %xmm2,%xmm2,%xmm5
    vsubsd %xmm5,%xmm1,%xmm6
    vaddsd %xmm3,%xmm6,%xmm6
    vmulsd %xmm6,%xmm6,%xmm6
    vmulsd K1312(%rip),%xmm6,%xmm6
    vsubsd %xmm3,%xmm1,%xmm7
    vmulsd %xmm7,%xmm7,%xmm7
    vmulsd K025(%rip),%xmm7,%xmm7
    vaddsd %xmm7,%xmm6,%xmm10
    /* beta3 */
    vaddsd %xmm3,%xmm3,%xmm5
    vsubsd %xmm5,%xmm2,%xmm6
    vaddsd %xmm4,%xmm6,%xmm6
    vmulsd %xmm6,%xmm6,%xmm6
    vmulsd K1312(%rip),%xmm6,%xmm6
    vaddsd %xmm5,%xmm5,%xmm7
    vsubsd %xmm7,%xmm12,%xmm8
    vaddsd %xmm4,%xmm8,%xmm8
    vmulsd %xmm8,%xmm8,%xmm8
    vmulsd K025(%rip),%xmm8,%xmm8
    vaddsd %xmm8,%xmm6,%xmm11
    /* tau */
    vsubsd %xmm11,%xmm9,%xmm5
    vandpd KABS(%rip),%xmm5,%xmm5
    vmovsd K1E36(%rip),%xmm13
    vaddsd %xmm13,%xmm9,%xmm12
    vdivsd %xmm12,%xmm5,%xmm12
    vaddsd K1(%rip),%xmm12,%xmm9
    vaddsd %xmm13,%xmm10,%xmm12
    vdivsd %xmm12,%xmm5,%xmm12
    vaddsd K1(%rip),%xmm12,%xmm10
    vaddsd %xmm13,%xmm11,%xmm12
    vdivsd %xmm12,%xmm5,%xmm12
    vaddsd K1(%rip),%xmm12,%xmm11
    /* plus */
    vmulsd K01(%rip),%xmm9,%xmm5
    vmulsd K06(%rip),%xmm10,%xmm6
    vmulsd K03(%rip),%xmm11,%xmm7
    vmulsd K13(%rip),%xmm0,%xmm12
    vmulsd K76(%rip),%xmm1,%xmm13
    vsubsd %xmm13,%xmm12,%xmm12
    vmulsd K116(%rip),%xmm2,%xmm13
    vaddsd %xmm13,%xmm12,%xmm12
    vmulsd %xmm5,%xmm12,%xmm14
    vmulsd K16(%rip),%xmm1,%xmm12
    vmulsd K56(%rip),%xmm2,%xmm13
    vsubsd %xmm12,%xmm13,%xmm12
    vmulsd K13(%rip),%xmm3,%xmm13
    vaddsd %xmm13,%xmm12,%xmm12
    vmulsd %xmm6,%xmm12,%xmm12
    vaddsd %xmm12,%xmm14,%xmm14
    vmulsd K13(%rip),%xmm2,%xmm12
    vmulsd K56(%rip),%xmm3,%xmm13
    vaddsd %xmm13,%xmm12,%xmm12
    vmulsd K16(%rip),%xmm4,%xmm13
    vsubsd %xmm13,%xmm12,%xmm12
    vmulsd %xmm7,%xmm12,%xmm12
    vaddsd %xmm12,%xmm14,%xmm14
    vaddsd %xmm6,%xmm5,%xmm12
    vaddsd %xmm7,%xmm12,%xmm12
    vdivsd %xmm12,%xmm14,%xmm14
    vmulsd FV(%rsp),%xmm14,%xmm14
    vmulsd OMF(%rsp),%xmm2,%xmm13
    vaddsd %xmm13,%xmm14,%xmm14
    /* minus */
    vmulsd K03(%rip),%xmm9,%xmm5
    vmulsd K06(%rip),%xmm10,%xmm6
    vmulsd K01(%rip),%xmm11,%xmm7
    vmulsd K16(%rip),%xmm0,%xmm12
    vmulsd K56(%rip),%xmm1,%xmm13
    vsubsd %xmm12,%xmm13,%xmm12
    vmulsd K13(%rip),%xmm2,%xmm13
    vaddsd %xmm13,%xmm12,%xmm12
    vmulsd %xmm5,%xmm12,%xmm15
    vmulsd K13(%rip),%xmm1,%xmm12
    vmulsd K56(%rip),%xmm2,%xmm13
    vaddsd %xmm13,%xmm12,%xmm12
    vmulsd K16(%rip),%xmm3,%xmm13
    vsubsd %xmm13,%xmm12,%xmm12
    vmulsd %xmm6,%xmm12,%xmm12
    vaddsd %xmm12,%xmm15,%xmm15
    vmulsd K116(%rip),%xmm2,%xmm12
    vmulsd K76(%rip),%xmm3,%xmm13
    vsubsd %xmm13,%xmm12,%xmm12
    vmulsd K13(%rip),%xmm4,%xmm13
    vaddsd %xmm13,%xmm12,%xmm12
    vmulsd %xmm7,%xmm12,%xmm12
    vaddsd %xmm12,%xmm15,%xmm15
    vaddsd %xmm6,%xmm5,%xmm12
    vaddsd %xmm7,%xmm12,%xmm12
    vdivsd %xmm12,%xmm15,%xmm15
    vmulsd FV(%rsp),%xmm15,%xmm15
    vmulsd OMF(%rsp),%xmm2,%xmm13
    vaddsd %xmm13,%xmm15,%xmm15
    /* monotonicity check */
    vsubsd %xmm2,%xmm14,%xmm12
    vsubsd %xmm15,%xmm2,%xmm13
    vmulsd %xmm13,%xmm12,%xmm12
    vxorpd %xmm13,%xmm13,%xmm13
    vucomisd %xmm12,%xmm13
    jae .Lcol
    testq %r11,%r11
    jz .Lst
    vmovapd %xmm15,%xmm14
    jmp .Lst
.Lcol:
    vmovapd %xmm2,%xmm14
.Lst:
    vmovsd %xmm14,(%r10,%rax,8)
    incq %rax
    cmpq $7,%rax
    jb .Lvar
    testq %r11,%r11
    jnz .Lcelldone
    movl $1,%r11d
    leaq 56(%r9),%rsi
    leaq 56(%rsp),%r10
    jmp .Lcell
.Lcelldone:
    /* clamp */
    vmovsd SD(%rsp),%xmm0
    vmovsd SP_(%rsp),%xmm1
    vmaxsd 0(%rsp),%xmm0,%xmm2
    vmovsd %xmm2,0(%rsp)
    vmaxsd 56(%rsp),%xmm0,%xmm2
    vmovsd %xmm2,56(%rsp)
    vmaxsd 32(%rsp),%xmm1,%xmm2
    vmovsd %xmm2,32(%rsp)
    vmaxsd 88(%rsp),%xmm1,%xmm2
    vmovsd %xmm2,88(%rsp)
    /* H */
    xorl %r8d,%r8d
    cmpq $0,(%r14,%rbx,8)
    jne .LsetH
    cmpq $0,8(%r14,%rbx,8)
    je .LnoH
.LsetH:
    movl $1,%r8d
.LnoH:
    /* tiny checks */
    vmovsd TINY(%rsp),%xmm0
    vucomisd 0(%rsp),%xmm0
    ja .Lzero
    vucomisd 32(%rsp),%xmm0
    ja .Lzero
    vucomisd 56(%rsp),%xmm0
    ja .Lzero
    vucomisd 88(%rsp),%xmm0
    ja .Lzero
    STATE 0,%rsp,FLa,ULa
    STATE 56,%rsp,FRa,URa
    /* wave speeds */
    vmovsd 40(%rsp),%xmm0
    vmulsd 32(%rsp),%xmm0,%xmm0
    vdivsd 0(%rsp),%xmm0,%xmm0
    vsqrtsd %xmm0,%xmm0,%xmm0
    vmovsd 96(%rsp),%xmm1
    vmulsd 88(%rsp),%xmm1,%xmm1
    vdivsd 56(%rsp),%xmm1,%xmm1
    vsqrtsd %xmm1,%xmm1,%xmm1
    vmovsd 8(%rsp),%xmm2
    vmovsd 64(%rsp),%xmm3
    vsubsd %xmm0,%xmm2,%xmm4
    vsubsd %xmm1,%xmm3,%xmm5
    vminsd %xmm5,%xmm4,%xmm4
    vaddsd %xmm0,%xmm2,%xmm6
    vaddsd %xmm1,%xmm3,%xmm7
    vmaxsd %xmm7,%xmm6,%xmm6
    vmovsd %xmm4,SLo(%rsp)
    vmovsd %xmm6,SRo(%rsp)
    testq %r15,%r15
    jz .Lhllc
    testq %r8,%r8
    jz .Lhllc
    /* hybrid */
    vmovsd SLo(%rsp),%xmm6
    vmovsd SRo(%rsp),%xmm7
    vxorpd %xmm15,%xmm15,%xmm15
    vucomisd %xmm15,%xmm6
    ja .Lcopyl
    vucomisd %xmm7,%xmm15
    ja .Lcopyr
    vmulsd %xmm7,%xmm6,%xmm8
    vsubsd %xmm6,%xmm7,%xmm9
    xorl %ecx,%ecx
.Lhy:
    vmovsd FLa(%rsp,%rcx,8),%xmm0
    vmulsd %xmm7,%xmm0,%xmm0
    vmovsd FRa(%rsp,%rcx,8),%xmm1
    vmulsd %xmm6,%xmm1,%xmm1
    vsubsd %xmm1,%xmm0,%xmm0
    vmovsd URa(%rsp,%rcx,8),%xmm1
    vsubsd ULa(%rsp,%rcx,8),%xmm1,%xmm1
    vmulsd %xmm8,%xmm1,%xmm1
    vaddsd %xmm1,%xmm0,%xmm0
    vdivsd %xmm9,%xmm0,%xmm0
    vmovsd %xmm0,FR(%rsp,%rcx,8)
    incq %rcx
    cmpq $5,%rcx
    jb .Lhy
    jmp .Lvisc
.Lhllc:
    vmovsd SLo(%rsp),%xmm6
    vxorpd %xmm15,%xmm15,%xmm15
    vucomisd %xmm15,%xmm6
    jae .Lcopyl
    vmovsd SRo(%rsp),%xmm7
    vmovsd 0(%rsp),%xmm0
    vmovsd 8(%rsp),%xmm1
    vmovsd 32(%rsp),%xmm2
    vmovsd 56(%rsp),%xmm3
    vmovsd 64(%rsp),%xmm4
    vmovsd 88(%rsp),%xmm5
    vsubsd %xmm1,%xmm6,%xmm8
    vsubsd %xmm4,%xmm7,%xmm9
    vmulsd %xmm4,%xmm3,%xmm10
    vmulsd %xmm9,%xmm10,%xmm10
    vmulsd %xmm1,%xmm0,%xmm11
    vmulsd %xmm8,%xmm11,%xmm11
    vsubsd %xmm11,%xmm10,%xmm10
    vaddsd %xmm2,%xmm10,%xmm10
    vsubsd %xmm5,%xmm10,%xmm10
    vmulsd %xmm9,%xmm3,%xmm12
    vmulsd %xmm8,%xmm0,%xmm13
    vsubsd %xmm13,%xmm12,%xmm12
    vdivsd %xmm12,%xmm10,%xmm10
    vmovsd %xmm10,QS(%rsp)
    vsubsd %xmm1,%xmm10,%xmm14
    vmulsd %xmm14,%xmm13,%xmm13
    vaddsd %xmm2,%xmm13,%xmm13
    vmovsd %xmm13,PS(%rsp)
    vucomisd %xmm15,%xmm10
    jae .Lstarl
    vucomisd %xmm15,%xmm7
    jae .Lstarr
    jmp .Lcopyr
.Lstarl:
    STAR 0,FLa,ULa,SLo
    jmp .Lvisc
.Lstarr:
    STAR 56,FRa,URa,SRo
    jmp .Lvisc
.Lcopyl:
    COPY FLa,FR
    jmp .Lvisc
.Lcopyr:
    COPY FRa,FR
    jmp .Lvisc
.Lzero:
    vxorpd %xmm0,%xmm0,%xmm0
    vmovsd %xmm0,FR+0(%rsp)
    vmovsd %xmm0,FR+8(%rsp)
    vmovsd %xmm0,FR+16(%rsp)
    vmovsd %xmm0,FR+24(%rsp)
    vmovsd %xmm0,FR+32(%rsp)
.Lvisc:
    STATE 0,%r9,FDUM,WA
    STATE 56,%r9,FDUM,WB
    vmovsd 8(%r9),%xmm0
    vsubsd 64(%r9),%xmm0,%xmm0
    vxorpd %xmm1,%xmm1,%xmm1
    vmaxsd %xmm1,%xmm0,%xmm0
    vmulsd CV(%rsp),%xmm0,%xmm0
    .irp k,0,8,16,24,32
    vmovsd WA+\k(%rsp),%xmm1
    vsubsd WB+\k(%rsp),%xmm1,%xmm1
    vmulsd %xmm0,%xmm1,%xmm1
    vaddsd FR+\k(%rsp),%xmm1,%xmm1
    vmovsd %xmm1,\k(%rbp)
    .endr
    addq $56,%r9
    addq $40,%rbp
    incq %rbx
    cmpq %r12,%rbx
    jbe .Lface

    vzeroupper
    addq $568,%rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size ni_faceflux, .-ni_faceflux

    .section .rodata
    .p2align 4
KABS:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .p2align 3
K1312:  .double 1.0833333333333333
K025:   .double 0.25
K1E36:  .double 1e-36
K1:     .double 1.0
K01:    .double 0.1
K06:    .double 0.6
K03:    .double 0.3
K13:    .double 0.33333333333333331
K76:    .double 1.1666666666666667
K116:   .double 1.8333333333333333
K56:    .double 0.83333333333333337
K16:    .double 0.16666666666666666
KHALF:  .double 0.5
K085:   .double 0.85
K075:   .double 0.75
KETA:   .double 1e-99
    .section .note.GNU-stack,"",@progbits
