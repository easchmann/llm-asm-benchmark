    .text
    .globl ni_faceflux
    .type ni_faceflux, @function

# Stack frame offsets (relative to %rsp after the prologue):
#   0 tiny, 8 smalldens, 16 smallpres, 24 cvisc
#   64 Rprev[7], 128 Rn[7], 192 Ln[7]
#   256 CL[5], 296 FL[5], 336 CR[5], 376 FR[5], 416 cL, 424 cR
#   448 CA[5], 488 CB[5]

# WENO reconstruction of one face value; inputs are xmm registers, result in xmm5
.macro WENO a0,a1,a2,a3,a4
    movapd \a0,%xmm5
    addsd  \a2,%xmm5
    movapd \a1,%xmm6
    addsd  %xmm6,%xmm6
    subsd  %xmm6,%xmm5
    mulsd  %xmm5,%xmm5
    mulsd  c1312(%rip),%xmm5
    movapd \a2,%xmm7
    mulsd  c3(%rip),%xmm7
    addsd  \a0,%xmm7
    addsd  %xmm6,%xmm6
    subsd  %xmm6,%xmm7
    mulsd  %xmm7,%xmm7
    mulsd  c025(%rip),%xmm7
    addsd  %xmm7,%xmm5
    # b2
    movapd \a2,%xmm6
    addsd  %xmm6,%xmm6
    movapd \a1,%xmm8
    addsd  \a3,%xmm8
    subsd  %xmm6,%xmm8
    mulsd  %xmm8,%xmm8
    mulsd  c1312(%rip),%xmm8
    movapd \a1,%xmm9
    subsd  \a3,%xmm9
    mulsd  %xmm9,%xmm9
    mulsd  c025(%rip),%xmm9
    addsd  %xmm9,%xmm8
    # b3
    movapd \a3,%xmm6
    addsd  %xmm6,%xmm6
    movapd \a2,%xmm10
    addsd  \a4,%xmm10
    subsd  %xmm6,%xmm10
    mulsd  %xmm10,%xmm10
    mulsd  c1312(%rip),%xmm10
    addsd  %xmm6,%xmm6
    movapd \a2,%xmm9
    mulsd  c3(%rip),%xmm9
    subsd  %xmm6,%xmm9
    addsd  \a4,%xmm9
    mulsd  %xmm9,%xmm9
    mulsd  c025(%rip),%xmm9
    addsd  %xmm9,%xmm10
    # tau
    movapd %xmm5,%xmm6
    subsd  %xmm10,%xmm6
    andpd  absmask(%rip),%xmm6
    addsd  ceps(%rip),%xmm5
    movapd %xmm6,%xmm7
    divsd  %xmm5,%xmm7
    addsd  one(%rip),%xmm7
    addsd  ceps(%rip),%xmm8
    movapd %xmm6,%xmm9
    divsd  %xmm8,%xmm9
    addsd  one(%rip),%xmm9
    addsd  ceps(%rip),%xmm10
    divsd  %xmm10,%xmm6
    addsd  one(%rip),%xmm6
    mulsd  c01(%rip),%xmm7
    mulsd  c06(%rip),%xmm9
    mulsd  c03(%rip),%xmm6
    movapd %xmm7,%xmm11
    addsd  %xmm9,%xmm11
    addsd  %xmm6,%xmm11
    # numerators
    movapd \a0,%xmm5
    addsd  %xmm5,%xmm5
    movapd \a1,%xmm8
    mulsd  c7(%rip),%xmm8
    subsd  %xmm8,%xmm5
    movapd \a2,%xmm8
    mulsd  c11(%rip),%xmm8
    addsd  %xmm8,%xmm5
    mulsd  %xmm7,%xmm5
    movapd \a2,%xmm8
    mulsd  c5(%rip),%xmm8
    subsd  \a1,%xmm8
    movapd \a3,%xmm10
    addsd  %xmm10,%xmm10
    addsd  %xmm10,%xmm8
    mulsd  %xmm9,%xmm8
    addsd  %xmm8,%xmm5
    movapd \a2,%xmm8
    addsd  %xmm8,%xmm8
    movapd \a3,%xmm10
    mulsd  c5(%rip),%xmm10
    addsd  %xmm10,%xmm8
    subsd  \a4,%xmm8
    mulsd  %xmm6,%xmm8
    addsd  %xmm8,%xmm5
    divsd  %xmm11,%xmm5
    divsd  c6(%rip),%xmm5
.endm

# conserved vector, physical flux and sound speed of one side stored on the stack
.macro SIDE b,co,fo,cso
    movsd  \b+0(%rsp),%xmm0
    movsd  \b+8(%rsp),%xmm1
    movsd  \b+16(%rsp),%xmm2
    movsd  \b+24(%rsp),%xmm3
    movsd  \b+32(%rsp),%xmm4
    movsd  \b+40(%rsp),%xmm5
    mulsd  %xmm4,%xmm5
    divsd  %xmm0,%xmm5
    sqrtsd %xmm5,%xmm5
    movsd  %xmm5,\cso(%rsp)
    movsd  %xmm0,\co+0(%rsp)
    movapd %xmm0,%xmm6
    mulsd  %xmm1,%xmm6
    movsd  %xmm6,\co+8(%rsp)
    movapd %xmm0,%xmm7
    mulsd  %xmm2,%xmm7
    movsd  %xmm7,\co+16(%rsp)
    movapd %xmm0,%xmm8
    mulsd  %xmm3,%xmm8
    movsd  %xmm8,\co+24(%rsp)
    movapd %xmm1,%xmm9
    mulsd  %xmm1,%xmm9
    movapd %xmm2,%xmm10
    mulsd  %xmm2,%xmm10
    addsd  %xmm10,%xmm9
    movapd %xmm3,%xmm10
    mulsd  %xmm3,%xmm10
    addsd  %xmm10,%xmm9
    mulsd  %xmm0,%xmm9
    mulsd  c05(%rip),%xmm9
    addsd  \b+48(%rsp),%xmm9
    movsd  %xmm9,\co+32(%rsp)
    movapd %xmm6,%xmm10
    movsd  %xmm10,\fo+0(%rsp)
    mulsd  %xmm1,%xmm6
    addsd  %xmm4,%xmm6
    movsd  %xmm6,\fo+8(%rsp)
    mulsd  %xmm1,%xmm7
    movsd  %xmm7,\fo+16(%rsp)
    mulsd  %xmm1,%xmm8
    movsd  %xmm8,\fo+24(%rsp)
    movapd %xmm9,%xmm10
    addsd  %xmm4,%xmm10
    mulsd  %xmm1,%xmm10
    movsd  %xmm10,\fo+32(%rsp)
.endm

# conserved vector (viscosity form) of the cell at %rsi+o, stored at d(%rsp)
.macro CVEC o,d
    movsd  \o+0(%rsi),%xmm1
    movsd  \o+8(%rsi),%xmm2
    movsd  \o+16(%rsi),%xmm3
    movsd  \o+24(%rsi),%xmm4
    movsd  %xmm1,\d+0(%rsp)
    movapd %xmm1,%xmm5
    mulsd  %xmm2,%xmm5
    movsd  %xmm5,\d+8(%rsp)
    movapd %xmm1,%xmm5
    mulsd  %xmm3,%xmm5
    movsd  %xmm5,\d+16(%rsp)
    movapd %xmm1,%xmm5
    mulsd  %xmm4,%xmm5
    movsd  %xmm5,\d+24(%rsp)
    mulsd  %xmm2,%xmm2
    mulsd  %xmm3,%xmm3
    mulsd  %xmm4,%xmm4
    addsd  %xmm3,%xmm2
    addsd  %xmm4,%xmm2
    mulsd  %xmm1,%xmm2
    mulsd  c05(%rip),%xmm2
    addsd  \o+48(%rsi),%xmm2
    movsd  %xmm2,\d+32(%rsp)
.endm

# star-state flux component
.macro FLUXC o
    subsd  \o(%rcx),%xmm4
    mulsd  %xmm12,%xmm4
    addsd  \o(%rdx),%xmm4
    movsd  %xmm4,\o(%rdi)
.endm

ni_faceflux:
    pushq  %rbx
    pushq  %rbp
    pushq  %r12
    pushq  %r13
    pushq  %r14
    pushq  %r15
    subq   $544,%rsp
    movsd  %xmm0,0(%rsp)
    movsd  %xmm1,8(%rsp)
    movsd  %xmm2,16(%rsp)
    movsd  %xmm3,24(%rsp)
    movq   %rdi,%r13
    movq   %rsi,%r14
    movq   %rdx,%r15
    movq   %r8,%rbx
    movq   %rcx,%rbp
    movq   $-1,%r12

.Lcell:
    leaq   3(%r12),%rax
    imulq  $56,%rax,%rax
    leaq   (%r14,%rax),%rsi
    # flattening coefficient
    movsd  88(%rsi),%xmm0
    subsd  -24(%rsi),%xmm0
    andpd  absmask(%rip),%xmm0
    movsd  144(%rsi),%xmm1
    subsd  -80(%rsi),%xmm1
    andpd  absmask(%rip),%xmm1
    maxsd  c1e99(%rip),%xmm1
    movapd %xmm0,%xmm2
    divsd  %xmm1,%xmm2
    movsd  40(%rsi),%xmm3
    mulsd  32(%rsi),%xmm3
    movapd %xmm0,%xmm4
    divsd  %xmm3,%xmm4
    movsd  one(%rip),%xmm15
    movsd  64(%rsi),%xmm5
    ucomisd 8(%rsi),%xmm5
    jae    .Lthdone
    movsd  c085(%rip),%xmm7
    subsd  %xmm2,%xmm7
    divsd  c010(%rip),%xmm7
    xorpd  %xmm9,%xmm9
    maxsd  %xmm9,%xmm7
    minsd  one(%rip),%xmm7
    movsd  c075(%rip),%xmm8
    subsd  %xmm4,%xmm8
    divsd  c050(%rip),%xmm8
    minsd  one(%rip),%xmm8
    maxsd  %xmm8,%xmm7
    minsd  one(%rip),%xmm7
    movapd %xmm7,%xmm15
.Lthdone:
    movsd  one(%rip),%xmm14
    subsd  %xmm15,%xmm14
    xorl   %r10d,%r10d
.Lvar:
    movsd  -112(%rsi,%r10,8),%xmm0
    movsd  -56(%rsi,%r10,8),%xmm1
    movsd  0(%rsi,%r10,8),%xmm2
    movsd  56(%rsi,%r10,8),%xmm3
    movsd  112(%rsi,%r10,8),%xmm4
    WENO %xmm0,%xmm1,%xmm2,%xmm3,%xmm4
    movapd %xmm5,%xmm12
    WENO %xmm4,%xmm3,%xmm2,%xmm1,%xmm0
    mulsd  %xmm15,%xmm12
    movapd %xmm2,%xmm6
    mulsd  %xmm14,%xmm6
    addsd  %xmm6,%xmm12
    mulsd  %xmm15,%xmm5
    addsd  %xmm6,%xmm5
    movapd %xmm12,%xmm7
    subsd  %xmm2,%xmm7
    movapd %xmm2,%xmm8
    subsd  %xmm5,%xmm8
    mulsd  %xmm8,%xmm7
    xorpd  %xmm9,%xmm9
    ucomisd %xmm9,%xmm7
    ja     .Lkeep
    movapd %xmm2,%xmm12
    movapd %xmm2,%xmm5
.Lkeep:
    movsd  %xmm12,128(%rsp,%r10,8)
    movsd  %xmm5,192(%rsp,%r10,8)
    incq   %r10
    cmpq   $7,%r10
    jb     .Lvar
    # floors
    movsd  128(%rsp),%xmm0
    maxsd  8(%rsp),%xmm0
    movsd  %xmm0,128(%rsp)
    movsd  192(%rsp),%xmm0
    maxsd  8(%rsp),%xmm0
    movsd  %xmm0,192(%rsp)
    movsd  160(%rsp),%xmm0
    maxsd  16(%rsp),%xmm0
    movsd  %xmm0,160(%rsp)
    movsd  224(%rsp),%xmm0
    maxsd  16(%rsp),%xmm0
    movsd  %xmm0,224(%rsp)

    testq  %r12,%r12
    js     .Lnext
    # ---- face c ----
    leaq   (%r12,%r12,4),%rax
    leaq   (%rbx,%rax,8),%rdi
    movsd  64(%rsp),%xmm0
    minsd  192(%rsp),%xmm0
    minsd  96(%rsp),%xmm0
    minsd  224(%rsp),%xmm0
    movsd  0(%rsp),%xmm1
    ucomisd %xmm0,%xmm1
    ja     .Lzero
    SIDE 64,256,296,416
    SIDE 192,336,376,424
    movsd  72(%rsp),%xmm12
    subsd  416(%rsp),%xmm12
    movsd  200(%rsp),%xmm1
    subsd  424(%rsp),%xmm1
    minsd  %xmm1,%xmm12
    movsd  72(%rsp),%xmm13
    addsd  416(%rsp),%xmm13
    movsd  200(%rsp),%xmm1
    addsd  424(%rsp),%xmm1
    maxsd  %xmm1,%xmm13
    xorpd  %xmm11,%xmm11
    testq  %rbp,%rbp
    jz     .Lnonhyb
    cmpq   $0,(%r15,%r12,8)
    jne    .Lhll
    cmpq   $0,8(%r15,%r12,8)
    je     .Lnonhyb
.Lhll:
    ucomisd %xmm11,%xmm12
    ja     .LcopyL
    ucomisd %xmm13,%xmm11
    ja     .LcopyR
    movapd %xmm13,%xmm14
    mulsd  %xmm12,%xmm14
    movapd %xmm13,%xmm15
    subsd  %xmm12,%xmm15
    xorl   %r10d,%r10d
.Lhl:
    movsd  296(%rsp,%r10,8),%xmm0
    mulsd  %xmm13,%xmm0
    movsd  376(%rsp,%r10,8),%xmm1
    mulsd  %xmm12,%xmm1
    subsd  %xmm1,%xmm0
    movsd  336(%rsp,%r10,8),%xmm2
    subsd  256(%rsp,%r10,8),%xmm2
    mulsd  %xmm14,%xmm2
    addsd  %xmm2,%xmm0
    divsd  %xmm15,%xmm0
    movsd  %xmm0,(%rdi,%r10,8)
    incq   %r10
    cmpq   $5,%r10
    jb     .Lhl
    jmp    .Lvisc

.Lnonhyb:
    ucomisd %xmm11,%xmm12
    jae    .LcopyL
    ucomisd %xmm13,%xmm11
    ja     .LcopyR
    movapd %xmm12,%xmm0
    subsd  72(%rsp),%xmm0
    mulsd  64(%rsp),%xmm0
    movapd %xmm13,%xmm1
    subsd  200(%rsp),%xmm1
    mulsd  192(%rsp),%xmm1
    movapd %xmm1,%xmm2
    mulsd  200(%rsp),%xmm2
    movapd %xmm0,%xmm3
    mulsd  72(%rsp),%xmm3
    subsd  %xmm3,%xmm2
    addsd  96(%rsp),%xmm2
    subsd  224(%rsp),%xmm2
    movapd %xmm1,%xmm3
    subsd  %xmm0,%xmm3
    divsd  %xmm3,%xmm2
    movapd %xmm2,%xmm3
    subsd  72(%rsp),%xmm3
    mulsd  %xmm0,%xmm3
    addsd  96(%rsp),%xmm3
    ucomisd %xmm11,%xmm2
    jb     .Lright
    leaq   64(%rsp),%rax
    leaq   256(%rsp),%rcx
    leaq   296(%rsp),%rdx
    jmp    .Lstar
.Lright:
    leaq   192(%rsp),%rax
    leaq   336(%rsp),%rcx
    leaq   376(%rsp),%rdx
    movapd %xmm13,%xmm12
.Lstar:
    movapd %xmm2,%xmm13
    movapd %xmm3,%xmm14
    movapd %xmm12,%xmm0
    subsd  8(%rax),%xmm0          # k
    movapd %xmm12,%xmm1
    subsd  %xmm13,%xmm1           # d
    movapd %xmm0,%xmm2
    divsd  %xmm1,%xmm2            # k/d
    movsd  (%rax),%xmm3
    mulsd  %xmm2,%xmm3            # star0
    movapd %xmm3,%xmm4
    FLUXC 0
    movapd %xmm3,%xmm4
    mulsd  %xmm13,%xmm4
    FLUXC 8
    movapd %xmm3,%xmm4
    mulsd  16(%rax),%xmm4
    FLUXC 16
    movapd %xmm3,%xmm4
    mulsd  24(%rax),%xmm4
    FLUXC 24
    movsd  32(%rcx),%xmm4
    mulsd  %xmm0,%xmm4
    movapd %xmm14,%xmm5
    mulsd  %xmm13,%xmm5
    addsd  %xmm5,%xmm4
    movsd  32(%rax),%xmm5
    mulsd  8(%rax),%xmm5
    subsd  %xmm5,%xmm4
    divsd  %xmm1,%xmm4
    FLUXC 32
    jmp    .Lvisc

.LcopyL:
    leaq   296(%rsp),%rdx
    jmp    .Lcopy
.LcopyR:
    leaq   376(%rsp),%rdx
.Lcopy:
    movsd  0(%rdx),%xmm0
    movsd  %xmm0,0(%rdi)
    movsd  8(%rdx),%xmm0
    movsd  %xmm0,8(%rdi)
    movsd  16(%rdx),%xmm0
    movsd  %xmm0,16(%rdi)
    movsd  24(%rdx),%xmm0
    movsd  %xmm0,24(%rdi)
    movsd  32(%rdx),%xmm0
    movsd  %xmm0,32(%rdi)
    jmp    .Lvisc

.Lzero:
    xorpd  %xmm0,%xmm0
    movsd  %xmm0,0(%rdi)
    movsd  %xmm0,8(%rdi)
    movsd  %xmm0,16(%rdi)
    movsd  %xmm0,24(%rdi)
    movsd  %xmm0,32(%rdi)

.Lvisc:
    movsd  24(%rsp),%xmm0
    xorpd  %xmm1,%xmm1
    ucomisd %xmm1,%xmm0
    jne    .Ldov
    jp     .Ldov
    jmp    .Lnext
.Ldov:
    movsd  -48(%rsi),%xmm0
    subsd  8(%rsi),%xmm0
    xorpd  %xmm1,%xmm1
    maxsd  %xmm1,%xmm0
    mulsd  24(%rsp),%xmm0
    CVEC -56,448
    CVEC 0,488
    xorl   %r10d,%r10d
.Lvl:
    movsd  448(%rsp,%r10,8),%xmm1
    subsd  488(%rsp,%r10,8),%xmm1
    mulsd  %xmm0,%xmm1
    addsd  (%rdi,%r10,8),%xmm1
    movsd  %xmm1,(%rdi,%r10,8)
    incq   %r10
    cmpq   $5,%r10
    jb     .Lvl

.Lnext:
    xorl   %r10d,%r10d
.Lcp:
    movsd  128(%rsp,%r10,8),%xmm0
    movsd  %xmm0,64(%rsp,%r10,8)
    incq   %r10
    cmpq   $7,%r10
    jb     .Lcp
    incq   %r12
    cmpq   %r13,%r12
    jle    .Lcell

    addq   $544,%rsp
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbp
    popq   %rbx
    ret
    .size ni_faceflux, .-ni_faceflux

    .section .rodata
    .balign 16
absmask: .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .balign 8
c1312:  .double 1.0833333333333333
c025:   .double 0.25
c3:     .double 3.0
c7:     .double 7.0
c11:    .double 11.0
c5:     .double 5.0
c6:     .double 6.0
ceps:   .double 1e-36
c01:    .double 0.1
c06:    .double 0.6
c03:    .double 0.3
one:    .double 1.0
c05:    .double 0.5
c1e99:  .double 1e-99
c085:   .double 0.85
c075:   .double 0.75
c010:   .double 0.10
c050:   .double 0.50

    .section .note.GNU-stack,"",@progbits
