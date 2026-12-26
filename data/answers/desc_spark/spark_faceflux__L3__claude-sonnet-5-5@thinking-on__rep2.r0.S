    .text
    .globl spark_faceflux
    .type spark_faceflux,@function

# Flattening term for cell j = c+k (rdi = pointer to cell c). Result is
# min-accumulated into xmm7.
.macro FLAT k
    movsd   32+(\k+1)*56(%rdi),%xmm0
    subsd   32+(\k-1)*56(%rdi),%xmm0
    andpd   %xmm15,%xmm0
    movsd   32+(\k+2)*56(%rdi),%xmm1
    subsd   32+(\k-2)*56(%rdi),%xmm1
    andpd   %xmm15,%xmm1
    maxsd   c1e99(%rip),%xmm1
    movapd  %xmm0,%xmm2
    divsd   %xmm1,%xmm2
    movsd   40+\k*56(%rdi),%xmm3
    mulsd   32+\k*56(%rdi),%xmm3
    divsd   %xmm3,%xmm0
    movapd  %xmm10,%xmm4
    subsd   %xmm2,%xmm4
    divsd   %xmm13,%xmm4
    maxsd   %xmm9,%xmm4
    minsd   %xmm8,%xmm4
    movapd  %xmm11,%xmm5
    subsd   %xmm0,%xmm5
    divsd   %xmm14,%xmm5
    minsd   %xmm8,%xmm5
    maxsd   %xmm5,%xmm4
    movsd   8+(\k+1)*56(%rdi),%xmm6
    cmpltsd 8+(\k-1)*56(%rdi),%xmm6
    andpd   %xmm6,%xmm4
    andnpd  %xmm8,%xmm6
    orpd    %xmm6,%xmm4
    minsd   %xmm4,%xmm7
.endm

# Side computation: base register \b, scratch offset \X
.macro SIDE b, X
    movsd   0(\b),%xmm0
    movsd   8(\b),%xmm1
    movsd   16(\b),%xmm2
    movsd   24(\b),%xmm3
    movsd   32(\b),%xmm4
    movsd   40(\b),%xmm5
    mulsd   %xmm4,%xmm5
    divsd   %xmm0,%xmm5
    sqrtsd  %xmm5,%xmm5
    movsd   %xmm5,\X+80(%rsp)
    movapd  %xmm1,%xmm6
    mulsd   %xmm1,%xmm6
    movapd  %xmm2,%xmm7
    mulsd   %xmm2,%xmm7
    addsd   %xmm7,%xmm6
    movapd  %xmm3,%xmm7
    mulsd   %xmm3,%xmm7
    addsd   %xmm7,%xmm6
    mulsd   c05(%rip),%xmm6
    mulsd   %xmm0,%xmm6
    addsd   48(\b),%xmm6
    movsd   %xmm0,\X(%rsp)
    movsd   %xmm6,\X+32(%rsp)
    movapd  %xmm0,%xmm7
    mulsd   %xmm1,%xmm7
    movsd   %xmm7,\X+8(%rsp)
    movsd   %xmm7,\X+40(%rsp)
    movapd  %xmm7,%xmm8
    mulsd   %xmm1,%xmm8
    addsd   %xmm4,%xmm8
    movsd   %xmm8,\X+48(%rsp)
    movapd  %xmm7,%xmm8
    mulsd   %xmm2,%xmm8
    movsd   %xmm8,\X+56(%rsp)
    movapd  %xmm7,%xmm8
    mulsd   %xmm3,%xmm8
    movsd   %xmm8,\X+64(%rsp)
    movapd  %xmm0,%xmm8
    mulsd   %xmm2,%xmm8
    movsd   %xmm8,\X+16(%rsp)
    movapd  %xmm0,%xmm8
    mulsd   %xmm3,%xmm8
    movsd   %xmm8,\X+24(%rsp)
    addsd   %xmm4,%xmm6
    mulsd   %xmm1,%xmm6
    movsd   %xmm6,\X+72(%rsp)
.endm

# conserved vector of cell at \b: rho xmm0, mx xmm5, my xmm6, mz xmm7, E xmm8
.macro CONS b
    movsd   0(\b),%xmm0
    movsd   8(\b),%xmm5
    movsd   16(\b),%xmm6
    movsd   24(\b),%xmm7
    movapd  %xmm5,%xmm8
    mulsd   %xmm5,%xmm8
    movapd  %xmm6,%xmm9
    mulsd   %xmm6,%xmm9
    addsd   %xmm9,%xmm8
    movapd  %xmm7,%xmm9
    mulsd   %xmm7,%xmm9
    addsd   %xmm9,%xmm8
    mulsd   c05(%rip),%xmm8
    mulsd   %xmm0,%xmm8
    addsd   48(\b),%xmm8
    mulsd   %xmm0,%xmm5
    mulsd   %xmm0,%xmm6
    mulsd   %xmm0,%xmm7
.endm

# flux[k] = F + S*(star - U); star in xmm6, S in xmm8, rdx = scratch side base
.macro STARFLUX k, uo, fo
    movapd  %xmm6,%xmm5
    subsd   \uo(%rdx),%xmm5
    mulsd   %xmm8,%xmm5
    addsd   \fo(%rdx),%xmm5
    movsd   %xmm5,8*\k(%r8)
.endm

# ---------------------------------------------------------------
# recon: rdi = pointer to cell c, rsi = output (14 doubles:
# 7 right-face values, then 7 left-face values). Clobbers rcx, rdx, xmm*.
recon:
    movsd   absmask(%rip),%xmm15
    movsd   c085(%rip),%xmm10
    movsd   c075(%rip),%xmm11
    movapd  %xmm10,%xmm13
    subsd   %xmm11,%xmm13
    movapd  %xmm11,%xmm14
    subsd   c025(%rip),%xmm14
    movsd   one(%rip),%xmm8
    xorpd   %xmm9,%xmm9
    movapd  %xmm8,%xmm7
    FLAT -1
    FLAT 0
    FLAT 1
    movapd  %xmm7,%xmm14
    movq    %rdi,%rdx
    movl    $7,%ecx
.Lvar:
    movsd   -112(%rdx),%xmm0
    movsd   -56(%rdx),%xmm1
    movsd   0(%rdx),%xmm2
    movsd   56(%rdx),%xmm3
    movsd   112(%rdx),%xmm4
    # b1
    movapd  %xmm1,%xmm5
    mulsd   c2(%rip),%xmm5
    movapd  %xmm0,%xmm6
    subsd   %xmm5,%xmm6
    addsd   %xmm2,%xmm6
    mulsd   %xmm6,%xmm6
    mulsd   c13_12(%rip),%xmm6
    movapd  %xmm1,%xmm5
    mulsd   c4(%rip),%xmm5
    movapd  %xmm0,%xmm7
    subsd   %xmm5,%xmm7
    movapd  %xmm2,%xmm5
    mulsd   c3(%rip),%xmm5
    addsd   %xmm5,%xmm7
    mulsd   %xmm7,%xmm7
    mulsd   c025(%rip),%xmm7
    addsd   %xmm7,%xmm6
    # b2
    movapd  %xmm2,%xmm5
    mulsd   c2(%rip),%xmm5
    movapd  %xmm1,%xmm7
    subsd   %xmm5,%xmm7
    addsd   %xmm3,%xmm7
    mulsd   %xmm7,%xmm7
    mulsd   c13_12(%rip),%xmm7
    movapd  %xmm1,%xmm5
    subsd   %xmm3,%xmm5
    mulsd   %xmm5,%xmm5
    mulsd   c025(%rip),%xmm5
    addsd   %xmm5,%xmm7
    # b3
    movapd  %xmm3,%xmm5
    mulsd   c2(%rip),%xmm5
    movapd  %xmm2,%xmm8
    subsd   %xmm5,%xmm8
    addsd   %xmm4,%xmm8
    mulsd   %xmm8,%xmm8
    mulsd   c13_12(%rip),%xmm8
    movapd  %xmm2,%xmm5
    mulsd   c3(%rip),%xmm5
    movapd  %xmm3,%xmm9
    mulsd   c4(%rip),%xmm9
    subsd   %xmm9,%xmm5
    addsd   %xmm4,%xmm5
    mulsd   %xmm5,%xmm5
    mulsd   c025(%rip),%xmm5
    addsd   %xmm5,%xmm8
    # tau
    movapd  %xmm6,%xmm9
    subsd   %xmm8,%xmm9
    andpd   %xmm15,%xmm9
    addsd   c1e36(%rip),%xmm6
    addsd   c1e36(%rip),%xmm7
    addsd   c1e36(%rip),%xmm8
    movapd  %xmm9,%xmm10
    divsd   %xmm6,%xmm10
    addsd   one(%rip),%xmm10
    movapd  %xmm9,%xmm11
    divsd   %xmm7,%xmm11
    addsd   one(%rip),%xmm11
    movapd  %xmm9,%xmm12
    divsd   %xmm8,%xmm12
    addsd   one(%rip),%xmm12
    # right weights
    movapd  %xmm10,%xmm5
    mulsd   c01(%rip),%xmm5
    movapd  %xmm11,%xmm6
    mulsd   c06(%rip),%xmm6
    movapd  %xmm12,%xmm7
    mulsd   c03(%rip),%xmm7
    movapd  %xmm5,%xmm9
    addsd   %xmm6,%xmm9
    addsd   %xmm7,%xmm9
    # q1
    movapd  %xmm0,%xmm13
    mulsd   c2(%rip),%xmm13
    movapd  %xmm1,%xmm8
    mulsd   c7(%rip),%xmm8
    subsd   %xmm8,%xmm13
    movapd  %xmm2,%xmm8
    mulsd   c11(%rip),%xmm8
    addsd   %xmm8,%xmm13
    divsd   c6(%rip),%xmm13
    mulsd   %xmm5,%xmm13
    # q2
    movapd  %xmm2,%xmm8
    mulsd   c5(%rip),%xmm8
    subsd   %xmm1,%xmm8
    movapd  %xmm3,%xmm5
    mulsd   c2(%rip),%xmm5
    addsd   %xmm5,%xmm8
    divsd   c6(%rip),%xmm8
    mulsd   %xmm6,%xmm8
    addsd   %xmm8,%xmm13
    # q3
    movapd  %xmm2,%xmm8
    mulsd   c2(%rip),%xmm8
    movapd  %xmm3,%xmm5
    mulsd   c5(%rip),%xmm5
    addsd   %xmm5,%xmm8
    subsd   %xmm4,%xmm8
    divsd   c6(%rip),%xmm8
    mulsd   %xmm7,%xmm8
    addsd   %xmm8,%xmm13
    divsd   %xmm9,%xmm13
    # left weights
    mulsd   c03(%rip),%xmm10
    mulsd   c01(%rip),%xmm12
    movapd  %xmm10,%xmm9
    addsd   %xmm6,%xmm9
    addsd   %xmm12,%xmm9
    # p1
    movapd  %xmm1,%xmm11
    mulsd   c5(%rip),%xmm11
    subsd   %xmm0,%xmm11
    movapd  %xmm2,%xmm5
    mulsd   c2(%rip),%xmm5
    addsd   %xmm5,%xmm11
    divsd   c6(%rip),%xmm11
    mulsd   %xmm10,%xmm11
    # p2
    movapd  %xmm1,%xmm7
    mulsd   c2(%rip),%xmm7
    movapd  %xmm2,%xmm5
    mulsd   c5(%rip),%xmm5
    addsd   %xmm5,%xmm7
    subsd   %xmm3,%xmm7
    divsd   c6(%rip),%xmm7
    mulsd   %xmm6,%xmm7
    addsd   %xmm7,%xmm11
    # p3
    movapd  %xmm2,%xmm7
    mulsd   c11(%rip),%xmm7
    movapd  %xmm3,%xmm5
    mulsd   c7(%rip),%xmm5
    subsd   %xmm5,%xmm7
    movapd  %xmm4,%xmm5
    mulsd   c2(%rip),%xmm5
    addsd   %xmm5,%xmm7
    divsd   c6(%rip),%xmm7
    mulsd   %xmm12,%xmm7
    addsd   %xmm7,%xmm11
    divsd   %xmm9,%xmm11
    # mix with flattening coefficient
    movsd   one(%rip),%xmm8
    subsd   %xmm14,%xmm8
    movapd  %xmm2,%xmm9
    mulsd   %xmm8,%xmm9
    mulsd   %xmm14,%xmm13
    addsd   %xmm9,%xmm13
    mulsd   %xmm14,%xmm11
    addsd   %xmm9,%xmm11
    # monotonicity
    movapd  %xmm13,%xmm5
    subsd   %xmm2,%xmm5
    movapd  %xmm2,%xmm7
    subsd   %xmm11,%xmm7
    mulsd   %xmm7,%xmm5
    xorpd   %xmm7,%xmm7
    cmplesd %xmm7,%xmm5
    movapd  %xmm5,%xmm6
    movapd  %xmm2,%xmm7
    andpd   %xmm5,%xmm7
    andnpd  %xmm13,%xmm5
    orpd    %xmm7,%xmm5
    movapd  %xmm2,%xmm7
    andpd   %xmm6,%xmm7
    andnpd  %xmm11,%xmm6
    orpd    %xmm7,%xmm6
    movsd   %xmm5,0(%rsi)
    movsd   %xmm6,56(%rsi)
    addq    $8,%rdx
    addq    $8,%rsi
    decl    %ecx
    jnz     .Lvar
    ret

# ---------------------------------------------------------------
spark_faceflux:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $488,%rsp
    movq    %rdi,%rbx
    movq    %rsi,%rbp
    movq    %rdx,%r15
    movq    %rcx,%r9
    movsd   %xmm0,224(%rsp)
    movsd   %xmm1,232(%rsp)
    movsd   %xmm2,240(%rsp)
    movsd   %xmm3,248(%rsp)
    movq    %rsp,%r12
    leaq    112(%rsp),%r13
    leaq    168(%rbp),%rdi
    movq    %r12,%rsi
    call    recon
    xorq    %r14,%r14

.Lloop:
    imulq   $56,%r14,%rax
    leaq    224(%rbp,%rax),%rdi
    movq    %r13,%rsi
    call    recon
    movsd   232(%rsp),%xmm1
    movsd   240(%rsp),%xmm2
    movsd   0(%r12),%xmm0
    maxsd   %xmm1,%xmm0
    movsd   %xmm0,0(%r12)
    movsd   32(%r12),%xmm0
    maxsd   %xmm2,%xmm0
    movsd   %xmm0,32(%r12)
    movsd   56(%r13),%xmm0
    maxsd   %xmm1,%xmm0
    movsd   %xmm0,56(%r13)
    movsd   88(%r13),%xmm0
    maxsd   %xmm2,%xmm0
    movsd   %xmm0,88(%r13)
    movsd   224(%rsp),%xmm0
    ucomisd 0(%r12),%xmm0
    ja      .Lzero
    ucomisd 32(%r12),%xmm0
    ja      .Lzero
    ucomisd 56(%r13),%xmm0
    ja      .Lzero
    ucomisd 88(%r13),%xmm0
    ja      .Lzero

    SIDE    %r12,256
    leaq    56(%r13),%rax
    SIDE    %rax,344
    movsd   8(%r12),%xmm0
    movapd  %xmm0,%xmm1
    subsd   336(%rsp),%xmm0
    addsd   336(%rsp),%xmm1
    movsd   64(%r13),%xmm2
    movapd  %xmm2,%xmm3
    subsd   424(%rsp),%xmm2
    addsd   424(%rsp),%xmm3
    minsd   %xmm2,%xmm0
    maxsd   %xmm3,%xmm1
    movsd   %xmm0,432(%rsp)
    movsd   %xmm1,440(%rsp)

    testq   %r9,%r9
    jz      .Lhllc
    movq    (%r15,%r14,8),%rax
    orq     8(%r15,%r14,8),%rax
    jz      .Lhllc

    # HLL
    movsd   432(%rsp),%xmm8
    movsd   440(%rsp),%xmm9
    xorpd   %xmm7,%xmm7
    ucomisd %xmm7,%xmm8
    ja      .LcopyL
    ucomisd %xmm9,%xmm7
    ja      .LcopyR
    movapd  %xmm9,%xmm10
    mulsd   %xmm8,%xmm10
    movapd  %xmm9,%xmm11
    subsd   %xmm8,%xmm11
    xorl    %ecx,%ecx
1:
    movsd   296(%rsp,%rcx,8),%xmm0
    mulsd   %xmm9,%xmm0
    movsd   384(%rsp,%rcx,8),%xmm1
    mulsd   %xmm8,%xmm1
    subsd   %xmm1,%xmm0
    movsd   344(%rsp,%rcx,8),%xmm1
    subsd   256(%rsp,%rcx,8),%xmm1
    mulsd   %xmm10,%xmm1
    addsd   %xmm1,%xmm0
    divsd   %xmm11,%xmm0
    movsd   %xmm0,(%r8,%rcx,8)
    incq    %rcx
    cmpq    $5,%rcx
    jb      1b
    jmp     .Lvisc

.Lhllc:
    movsd   432(%rsp),%xmm8
    xorpd   %xmm7,%xmm7
    ucomisd %xmm7,%xmm8
    jae     .LcopyL
    movapd  %xmm8,%xmm1
    subsd   8(%r12),%xmm1
    mulsd   0(%r12),%xmm1
    movsd   440(%rsp),%xmm2
    subsd   64(%r13),%xmm2
    mulsd   56(%r13),%xmm2
    movapd  %xmm2,%xmm3
    mulsd   64(%r13),%xmm3
    movapd  %xmm1,%xmm4
    mulsd   8(%r12),%xmm4
    subsd   %xmm4,%xmm3
    addsd   32(%r12),%xmm3
    subsd   88(%r13),%xmm3
    movapd  %xmm2,%xmm4
    subsd   %xmm1,%xmm4
    divsd   %xmm4,%xmm3
    movapd  %xmm3,%xmm9
    movapd  %xmm3,%xmm10
    subsd   8(%r12),%xmm10
    mulsd   %xmm1,%xmm10
    addsd   32(%r12),%xmm10
    ucomisd %xmm7,%xmm9
    jae     .LuseL
    movsd   440(%rsp),%xmm0
    ucomisd %xmm0,%xmm7
    ja      .LcopyR
    movapd  %xmm0,%xmm8
    movq    %r13,%rax
    addq    $56,%rax
    leaq    344(%rsp),%rdx
    jmp     .Lstar
.LuseL:
    movq    %r12,%rax
    leaq    256(%rsp),%rdx
.Lstar:
    movsd   8(%rax),%xmm1
    movapd  %xmm8,%xmm2
    subsd   %xmm1,%xmm2
    movapd  %xmm8,%xmm3
    subsd   %xmm9,%xmm3
    movapd  %xmm2,%xmm4
    divsd   %xmm3,%xmm4
    movsd   0(%rdx),%xmm0
    mulsd   %xmm4,%xmm0
    movapd  %xmm0,%xmm6
    STARFLUX 0,0,40
    movapd  %xmm0,%xmm6
    mulsd   %xmm9,%xmm6
    STARFLUX 1,8,48
    movsd   16(%rdx),%xmm6
    mulsd   %xmm4,%xmm6
    STARFLUX 2,16,56
    movsd   24(%rdx),%xmm6
    mulsd   %xmm4,%xmm6
    STARFLUX 3,24,64
    movsd   32(%rdx),%xmm6
    mulsd   %xmm4,%xmm6
    movapd  %xmm10,%xmm7
    mulsd   %xmm9,%xmm7
    movsd   32(%rax),%xmm11
    mulsd   %xmm1,%xmm11
    subsd   %xmm11,%xmm7
    divsd   %xmm3,%xmm7
    addsd   %xmm7,%xmm6
    STARFLUX 4,32,72
    jmp     .Lvisc

.LcopyL:
    leaq    296(%rsp),%rax
    jmp     .Lcopy
.LcopyR:
    leaq    384(%rsp),%rax
.Lcopy:
    movsd   0(%rax),%xmm0
    movsd   %xmm0,0(%r8)
    movsd   8(%rax),%xmm0
    movsd   %xmm0,8(%r8)
    movsd   16(%rax),%xmm0
    movsd   %xmm0,16(%r8)
    movsd   24(%rax),%xmm0
    movsd   %xmm0,24(%r8)
    movsd   32(%rax),%xmm0
    movsd   %xmm0,32(%r8)
    jmp     .Lvisc

.Lzero:
    xorpd   %xmm0,%xmm0
    movsd   %xmm0,0(%r8)
    movsd   %xmm0,8(%r8)
    movsd   %xmm0,16(%r8)
    movsd   %xmm0,24(%r8)
    movsd   %xmm0,32(%r8)

.Lvisc:
    imulq   $56,%r14,%rax
    leaq    168(%rbp,%rax),%rcx
    leaq    224(%rbp,%rax),%rdx
    CONS    %rcx
    movapd  %xmm0,%xmm10
    movapd  %xmm5,%xmm11
    movapd  %xmm6,%xmm12
    movapd  %xmm7,%xmm13
    movapd  %xmm8,%xmm14
    CONS    %rdx
    subsd   %xmm0,%xmm10
    subsd   %xmm5,%xmm11
    subsd   %xmm6,%xmm12
    subsd   %xmm7,%xmm13
    subsd   %xmm8,%xmm14
    movsd   8(%rcx),%xmm15
    subsd   8(%rdx),%xmm15
    xorpd   %xmm1,%xmm1
    maxsd   %xmm1,%xmm15
    mulsd   248(%rsp),%xmm15
    mulsd   %xmm15,%xmm10
    addsd   0(%r8),%xmm10
    movsd   %xmm10,0(%r8)
    mulsd   %xmm15,%xmm11
    addsd   8(%r8),%xmm11
    movsd   %xmm11,8(%r8)
    mulsd   %xmm15,%xmm12
    addsd   16(%r8),%xmm12
    movsd   %xmm12,16(%r8)
    mulsd   %xmm15,%xmm13
    addsd   24(%r8),%xmm13
    movsd   %xmm13,24(%r8)
    mulsd   %xmm15,%xmm14
    addsd   32(%r8),%xmm14
    movsd   %xmm14,32(%r8)

    addq    $40,%r8
    xchgq   %r12,%r13
    incq    %r14
    cmpq    %rbx,%r14
    jbe     .Lloop

    addq    $488,%rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size spark_faceflux,.-spark_faceflux

    .section .rodata
    .p2align 4
absmask: .quad 0x7fffffffffffffff
         .quad 0
one:    .double 1.0
c05:    .double 0.5
c085:   .double 0.85
c075:   .double 0.75
c025:   .double 0.25
c1e99:  .double 1e-99
c1e36:  .double 1e-36
c2:     .double 2.0
c3:     .double 3.0
c4:     .double 4.0
c5:     .double 5.0
c6:     .double 6.0
c7:     .double 7.0
c11:    .double 11.0
c13_12: .double 1.0833333333333333
c01:    .double 0.1
c06:    .double 0.6
c03:    .double 0.3

    .section .note.GNU-stack,"",@progbits
