    .text
    .globl spark_faceflux
    .type spark_faceflux, @function

    .macro POLY ca, cb, cc, sa, sb, sc, dst
    movsd   \ca, \dst
    mulsd   \sa, \dst
    movsd   \cb, %xmm5
    mulsd   \sb, %xmm5
    addsd   %xmm5, \dst
    movsd   \cc, %xmm5
    mulsd   \sc, %xmm5
    addsd   %xmm5, \dst
    .endm

    .macro CHK off, lbl
    movsd   176(%rsp), %xmm1
    movsd   \off(%rsp), %xmm0
    ucomisd %xmm0, %xmm1
    jbe     9f
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    ja      \lbl
9:
    .endm

    .macro SIDE base, uo, fo
    movsd   \base+8(%rsp), %xmm0
    movapd  %xmm0, %xmm4
    mulsd   %xmm0, %xmm4
    movsd   \base+16(%rsp), %xmm1
    movapd  %xmm1, %xmm5
    mulsd   %xmm1, %xmm5
    addsd   %xmm5, %xmm4
    movsd   \base+24(%rsp), %xmm2
    movapd  %xmm2, %xmm5
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4
    movsd   \base(%rsp), %xmm3
    movsd   %xmm3, \uo(%rsp)
    movapd  %xmm3, %xmm5
    mulsd   %xmm0, %xmm5
    movsd   %xmm5, \uo+8(%rsp)
    movapd  %xmm3, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm5, \uo+16(%rsp)
    movapd  %xmm3, %xmm5
    mulsd   %xmm2, %xmm5
    movsd   %xmm5, \uo+24(%rsp)
    movsd   half(%rip), %xmm5
    mulsd   %xmm3, %xmm5
    mulsd   %xmm4, %xmm5
    addsd   \base+48(%rsp), %xmm5
    movsd   %xmm5, \uo+32(%rsp)
    movapd  %xmm3, %xmm6
    mulsd   %xmm0, %xmm6
    movsd   %xmm6, \fo(%rsp)
    movapd  %xmm6, %xmm7
    mulsd   %xmm0, %xmm7
    addsd   \base+32(%rsp), %xmm7
    movsd   %xmm7, \fo+8(%rsp)
    movapd  %xmm6, %xmm7
    mulsd   %xmm1, %xmm7
    movsd   %xmm7, \fo+16(%rsp)
    movapd  %xmm6, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, \fo+24(%rsp)
    addsd   \base+32(%rsp), %xmm5
    mulsd   %xmm0, %xmm5
    movsd   %xmm5, \fo+32(%rsp)
    .endm

    .macro COPYF off
    movsd   \off(%rsp), %xmm0
    movsd   %xmm0, (%r15)
    movsd   \off+8(%rsp), %xmm0
    movsd   %xmm0, 8(%r15)
    movsd   \off+16(%rsp), %xmm0
    movsd   %xmm0, 16(%r15)
    movsd   \off+24(%rsp), %xmm0
    movsd   %xmm0, 24(%r15)
    movsd   \off+32(%rsp), %xmm0
    movsd   %xmm0, 32(%r15)
    .endm

    .macro VISC k
    movapd  %xmm0, %xmm2
    mulsd   -56+8*\k(%r13), %xmm2
    movapd  %xmm1, %xmm3
    mulsd   8*\k(%r13), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm15, %xmm2
    addsd   8*\k(%r15), %xmm2
    movsd   %xmm2, 8*\k(%r15)
    .endm

spark_faceflux:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $456, %rsp
    movsd   %xmm0, 176(%rsp)
    movsd   %xmm1, 184(%rsp)
    movsd   %xmm2, 192(%rsp)
    movsd   %xmm3, 200(%rsp)
    movq    %rdi, 208(%rsp)
    movq    %rsi, 216(%rsp)
    movq    %rdx, 224(%rsp)
    movq    %rcx, 232(%rsp)
    movq    %r8, 240(%rsp)
    movq    %rdi, %rbx
    leaq    168(%rsi), %r13
    movq    $-1, %r12

.Lmain:
    /* flattening */
    movsd   one(%rip), %xmm7
    leaq    -56(%r13), %rax
    movl    $3, %ecx
.Lflat:
    movsd   88(%rax), %xmm0
    subsd   -24(%rax), %xmm0
    movsd   144(%rax), %xmm1
    subsd   -80(%rax), %xmm1
    andpd   absmask(%rip), %xmm0
    andpd   absmask(%rip), %xmm1
    movsd   c1e99(%rip), %xmm2
    maxsd   %xmm1, %xmm2
    movapd  %xmm0, %xmm3
    divsd   %xmm2, %xmm3
    movsd   40(%rax), %xmm4
    mulsd   32(%rax), %xmm4
    movapd  %xmm0, %xmm5
    divsd   %xmm4, %xmm5
    movsd   c085(%rip), %xmm2
    subsd   c075(%rip), %xmm2
    movsd   c085(%rip), %xmm6
    subsd   %xmm3, %xmm6
    divsd   %xmm2, %xmm6
    movsd   one(%rip), %xmm2
    minsd   %xmm6, %xmm2
    xorpd   %xmm6, %xmm6
    maxsd   %xmm2, %xmm6
    movsd   -48(%rax), %xmm3
    ucomisd 64(%rax), %xmm3
    ja      .Lfltrue
    movsd   one(%rip), %xmm6
    jmp     .Lfldone
.Lfltrue:
    movsd   c075(%rip), %xmm2
    subsd   c025(%rip), %xmm2
    movsd   c075(%rip), %xmm3
    subsd   %xmm5, %xmm3
    divsd   %xmm2, %xmm3
    movsd   one(%rip), %xmm2
    minsd   %xmm3, %xmm2
    maxsd   %xmm2, %xmm6
.Lfldone:
    minsd   %xmm6, %xmm7
    addq    $56, %rax
    decl    %ecx
    jnz     .Lflat
    movsd   %xmm7, 168(%rsp)

    /* reconstruct */
    xorl    %r14d, %r14d
.Lrec:
    movsd   -112(%r13,%r14), %xmm0
    movsd   -56(%r13,%r14), %xmm1
    movsd   (%r13,%r14), %xmm2
    movsd   56(%r13,%r14), %xmm3
    movsd   112(%r13,%r14), %xmm4
    /* b1 */
    movsd   c2(%rip), %xmm5
    mulsd   %xmm1, %xmm5
    movapd  %xmm0, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm6
    movsd   c4(%rip), %xmm5
    mulsd   %xmm1, %xmm5
    movapd  %xmm0, %xmm7
    subsd   %xmm5, %xmm7
    movsd   c3(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm7
    mulsd   %xmm6, %xmm6
    mulsd   %xmm7, %xmm7
    mulsd   c1312(%rip), %xmm6
    mulsd   c025(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movapd  %xmm6, %xmm8
    /* b2 */
    movsd   c2(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movapd  %xmm1, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm3, %xmm6
    movapd  %xmm1, %xmm7
    subsd   %xmm3, %xmm7
    mulsd   %xmm6, %xmm6
    mulsd   %xmm7, %xmm7
    mulsd   c1312(%rip), %xmm6
    mulsd   c025(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movapd  %xmm6, %xmm9
    /* b3 */
    movsd   c2(%rip), %xmm5
    mulsd   %xmm3, %xmm5
    movapd  %xmm2, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6
    movsd   c3(%rip), %xmm7
    movsd   c4(%rip), %xmm5
    mulsd   %xmm2, %xmm7
    mulsd   %xmm3, %xmm5
    subsd   %xmm5, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm6, %xmm6
    mulsd   %xmm7, %xmm7
    mulsd   c1312(%rip), %xmm6
    mulsd   c025(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movapd  %xmm6, %xmm10
    /* tau */
    movapd  %xmm8, %xmm11
    subsd   %xmm10, %xmm11
    andpd   absmask(%rip), %xmm11
    addsd   c1e36(%rip), %xmm8
    movapd  %xmm11, %xmm5
    divsd   %xmm8, %xmm5
    movsd   one(%rip), %xmm8
    addsd   %xmm5, %xmm8
    addsd   c1e36(%rip), %xmm9
    movapd  %xmm11, %xmm5
    divsd   %xmm9, %xmm5
    movsd   one(%rip), %xmm9
    addsd   %xmm5, %xmm9
    addsd   c1e36(%rip), %xmm10
    movapd  %xmm11, %xmm5
    divsd   %xmm10, %xmm5
    movsd   one(%rip), %xmm10
    addsd   %xmm5, %xmm10
    /* up */
    movsd   c01(%rip), %xmm12
    mulsd   %xmm8, %xmm12
    movsd   c06(%rip), %xmm13
    mulsd   %xmm9, %xmm13
    movsd   c03(%rip), %xmm14
    mulsd   %xmm10, %xmm14
    movapd  %xmm12, %xmm5
    addsd   %xmm13, %xmm5
    addsd   %xmm14, %xmm5
    movsd   one(%rip), %xmm6
    divsd   %xmm5, %xmm6
    mulsd   %xmm6, %xmm12
    mulsd   %xmm6, %xmm13
    mulsd   %xmm6, %xmm14
    POLY    k2_6(%rip), km7_6(%rip), k11_6(%rip), %xmm0, %xmm1, %xmm2, %xmm7
    mulsd   %xmm12, %xmm7
    POLY    km1_6(%rip), k5_6(%rip), k2_6(%rip), %xmm1, %xmm2, %xmm3, %xmm11
    mulsd   %xmm13, %xmm11
    addsd   %xmm11, %xmm7
    POLY    k2_6(%rip), k5_6(%rip), km1_6(%rip), %xmm2, %xmm3, %xmm4, %xmm11
    mulsd   %xmm14, %xmm11
    addsd   %xmm11, %xmm7
    movsd   168(%rsp), %xmm5
    mulsd   %xmm5, %xmm7
    movsd   one(%rip), %xmm6
    subsd   %xmm5, %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm7
    /* um */
    movsd   c03(%rip), %xmm12
    mulsd   %xmm8, %xmm12
    movsd   c06(%rip), %xmm13
    mulsd   %xmm9, %xmm13
    movsd   c01(%rip), %xmm14
    mulsd   %xmm10, %xmm14
    movapd  %xmm12, %xmm5
    addsd   %xmm13, %xmm5
    addsd   %xmm14, %xmm5
    movsd   one(%rip), %xmm6
    divsd   %xmm5, %xmm6
    mulsd   %xmm6, %xmm12
    mulsd   %xmm6, %xmm13
    mulsd   %xmm6, %xmm14
    POLY    km1_6(%rip), k5_6(%rip), k2_6(%rip), %xmm0, %xmm1, %xmm2, %xmm15
    mulsd   %xmm12, %xmm15
    POLY    k2_6(%rip), k5_6(%rip), km1_6(%rip), %xmm1, %xmm2, %xmm3, %xmm11
    mulsd   %xmm13, %xmm11
    addsd   %xmm11, %xmm15
    POLY    k11_6(%rip), km7_6(%rip), k2_6(%rip), %xmm2, %xmm3, %xmm4, %xmm11
    mulsd   %xmm14, %xmm11
    addsd   %xmm11, %xmm15
    movsd   168(%rsp), %xmm5
    mulsd   %xmm5, %xmm15
    movsd   one(%rip), %xmm6
    subsd   %xmm5, %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm15
    /* monotonicity */
    movapd  %xmm7, %xmm5
    subsd   %xmm2, %xmm5
    movapd  %xmm2, %xmm6
    subsd   %xmm15, %xmm6
    mulsd   %xmm6, %xmm5
    xorpd   %xmm6, %xmm6
    ucomisd %xmm5, %xmm6
    jb      .Lkeep
    movapd  %xmm2, %xmm7
    movapd  %xmm2, %xmm15
.Lkeep:
    movsd   %xmm7, 112(%rsp,%r14)
    movsd   %xmm15, 56(%rsp,%r14)
    addq    $8, %r14
    cmpq    $56, %r14
    jne     .Lrec
    movsd   112(%rsp), %xmm5
    maxsd   184(%rsp), %xmm5
    movsd   %xmm5, 112(%rsp)
    movsd   144(%rsp), %xmm5
    maxsd   192(%rsp), %xmm5
    movsd   %xmm5, 144(%rsp)
    movsd   56(%rsp), %xmm5
    maxsd   184(%rsp), %xmm5
    movsd   %xmm5, 56(%rsp)
    movsd   88(%rsp), %xmm5
    maxsd   192(%rsp), %xmm5
    movsd   %xmm5, 88(%rsp)

    testq   %r12, %r12
    js      .Lnext

    /* hll flag */
    xorl    %ebp, %ebp
    cmpq    $0, 232(%rsp)
    je      .Lhdone
    movq    224(%rsp), %rax
    cmpq    $0, (%rax,%r12,8)
    jne     .Lhset
    cmpq    $0, 8(%rax,%r12,8)
    je      .Lhdone
.Lhset:
    movl    $1, %ebp
.Lhdone:
    movq    240(%rsp), %r15
    leaq    (%r12,%r12,4), %rax
    leaq    (%r15,%rax,8), %r15

    /* riemann */
    CHK     0, .Lzero
    CHK     56, .Lzero
    CHK     32, .Lzero
    CHK     88, .Lzero
    movsd   40(%rsp), %xmm0
    mulsd   32(%rsp), %xmm0
    divsd   0(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   96(%rsp), %xmm1
    mulsd   88(%rsp), %xmm1
    divsd   56(%rsp), %xmm1
    sqrtsd  %xmm1, %xmm1
    movsd   8(%rsp), %xmm2
    subsd   %xmm0, %xmm2
    movsd   64(%rsp), %xmm3
    subsd   %xmm1, %xmm3
    movapd  %xmm2, %xmm8
    minsd   %xmm3, %xmm8
    movsd   8(%rsp), %xmm2
    addsd   %xmm0, %xmm2
    movsd   64(%rsp), %xmm3
    addsd   %xmm1, %xmm3
    movapd  %xmm2, %xmm9
    maxsd   %xmm3, %xmm9
    SIDE    0, 248, 328
    SIDE    56, 288, 368
    xorpd   %xmm15, %xmm15
    testl   %ebp, %ebp
    jz      .Lhllc
    /* HLL */
    ucomisd %xmm15, %xmm8
    ja      .LcopyFL
    ucomisd %xmm9, %xmm15
    ja      .LcopyFR
    movapd  %xmm9, %xmm4
    subsd   %xmm8, %xmm4
    xorl    %eax, %eax
.Lhllloop:
    movapd  %xmm9, %xmm0
    mulsd   328(%rsp,%rax), %xmm0
    movapd  %xmm8, %xmm1
    mulsd   368(%rsp,%rax), %xmm1
    subsd   %xmm1, %xmm0
    movapd  %xmm9, %xmm2
    mulsd   %xmm8, %xmm2
    movsd   288(%rsp,%rax), %xmm3
    subsd   248(%rsp,%rax), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm4, %xmm0
    movsd   %xmm0, (%r15,%rax)
    addq    $8, %rax
    cmpq    $40, %rax
    jne     .Lhllloop
    jmp     .Lvisc
.Lhllc:
    ucomisd %xmm15, %xmm8
    jae     .LcopyFL
    movapd  %xmm9, %xmm10
    subsd   64(%rsp), %xmm10
    movapd  %xmm8, %xmm11
    subsd   8(%rsp), %xmm11
    movsd   56(%rsp), %xmm0
    mulsd   64(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   0(%rsp), %xmm1
    mulsd   8(%rsp), %xmm1
    mulsd   %xmm11, %xmm1
    subsd   %xmm1, %xmm0
    addsd   32(%rsp), %xmm0
    subsd   88(%rsp), %xmm0
    movsd   56(%rsp), %xmm2
    mulsd   %xmm10, %xmm2
    movsd   0(%rsp), %xmm3
    mulsd   %xmm11, %xmm3
    subsd   %xmm3, %xmm2
    divsd   %xmm2, %xmm0
    movapd  %xmm0, %xmm12
    movapd  %xmm8, %xmm13
    subsd   %xmm12, %xmm13
    movapd  %xmm9, %xmm14
    subsd   %xmm12, %xmm14
    movsd   0(%rsp), %xmm15
    mulsd   %xmm11, %xmm15
    movapd  %xmm12, %xmm1
    subsd   8(%rsp), %xmm1
    mulsd   %xmm1, %xmm15
    addsd   32(%rsp), %xmm15
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm12
    jae     .Lleft
    ucomisd %xmm0, %xmm9
    jae     .Lright
    jmp     .LcopyFR
.Lleft:
    movsd   248(%rsp), %xmm0
    mulsd   %xmm11, %xmm0
    divsd   %xmm13, %xmm0
    movsd   %xmm0, 408(%rsp)
    mulsd   %xmm12, %xmm0
    movsd   %xmm0, 416(%rsp)
    movsd   264(%rsp), %xmm0
    mulsd   %xmm11, %xmm0
    divsd   %xmm13, %xmm0
    movsd   %xmm0, 424(%rsp)
    movsd   272(%rsp), %xmm0
    mulsd   %xmm11, %xmm0
    divsd   %xmm13, %xmm0
    movsd   %xmm0, 432(%rsp)
    movsd   280(%rsp), %xmm0
    mulsd   %xmm11, %xmm0
    divsd   %xmm13, %xmm0
    movapd  %xmm15, %xmm1
    mulsd   %xmm12, %xmm1
    movsd   32(%rsp), %xmm2
    mulsd   8(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   %xmm13, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 440(%rsp)
    movapd  %xmm8, %xmm0
    leaq    248(%rsp), %rdx
    leaq    328(%rsp), %rcx
    jmp     .Ltail
.Lright:
    movsd   288(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    divsd   %xmm14, %xmm0
    movsd   %xmm0, 408(%rsp)
    mulsd   %xmm12, %xmm0
    movsd   %xmm0, 416(%rsp)
    movsd   304(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    divsd   %xmm14, %xmm0
    movsd   %xmm0, 424(%rsp)
    movsd   312(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    divsd   %xmm14, %xmm0
    movsd   %xmm0, 432(%rsp)
    movsd   320(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    divsd   %xmm14, %xmm0
    movapd  %xmm15, %xmm1
    mulsd   %xmm12, %xmm1
    movsd   88(%rsp), %xmm2
    mulsd   64(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   %xmm14, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 440(%rsp)
    movapd  %xmm9, %xmm0
    leaq    288(%rsp), %rdx
    leaq    368(%rsp), %rcx
.Ltail:
    xorl    %eax, %eax
.Ltl:
    movsd   408(%rsp,%rax), %xmm1
    subsd   (%rdx,%rax), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rcx,%rax), %xmm1
    movsd   %xmm1, (%r15,%rax)
    addq    $8, %rax
    cmpq    $40, %rax
    jne     .Ltl
    jmp     .Lvisc
.LcopyFL:
    COPYF   328
    jmp     .Lvisc
.LcopyFR:
    COPYF   368
    jmp     .Lvisc
.Lzero:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r15)
    movsd   %xmm0, 8(%r15)
    movsd   %xmm0, 16(%r15)
    movsd   %xmm0, 24(%r15)
    movsd   %xmm0, 32(%r15)

.Lvisc:
    movsd   -48(%r13), %xmm0
    subsd   8(%r13), %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm0, %xmm1
    movsd   200(%rsp), %xmm15
    mulsd   %xmm1, %xmm15
    movsd   -56(%r13), %xmm0
    movsd   (%r13), %xmm1
    movapd  %xmm0, %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm15, %xmm2
    addsd   (%r15), %xmm2
    movsd   %xmm2, (%r15)
    VISC    1
    VISC    2
    VISC    3
    /* ea */
    movsd   -48(%r13), %xmm4
    mulsd   %xmm4, %xmm4
    movsd   -40(%r13), %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm4
    movsd   -32(%r13), %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm4
    movapd  %xmm0, %xmm5
    mulsd   half(%rip), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   -8(%r13), %xmm5
    /* eb */
    movsd   8(%r13), %xmm6
    mulsd   %xmm6, %xmm6
    movsd   16(%r13), %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    movsd   24(%r13), %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    movapd  %xmm1, %xmm7
    mulsd   half(%rip), %xmm7
    mulsd   %xmm6, %xmm7
    addsd   48(%r13), %xmm7
    subsd   %xmm7, %xmm5
    mulsd   %xmm15, %xmm5
    addsd   32(%r15), %xmm5
    movsd   %xmm5, 32(%r15)

.Lnext:
    movsd   112(%rsp), %xmm0
    movsd   %xmm0, 0(%rsp)
    movsd   120(%rsp), %xmm0
    movsd   %xmm0, 8(%rsp)
    movsd   128(%rsp), %xmm0
    movsd   %xmm0, 16(%rsp)
    movsd   136(%rsp), %xmm0
    movsd   %xmm0, 24(%rsp)
    movsd   144(%rsp), %xmm0
    movsd   %xmm0, 32(%rsp)
    movsd   152(%rsp), %xmm0
    movsd   %xmm0, 40(%rsp)
    movsd   160(%rsp), %xmm0
    movsd   %xmm0, 48(%rsp)
    addq    $56, %r13
    incq    %r12
    cmpq    %rbx, %r12
    jle     .Lmain

    addq    $456, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size spark_faceflux, .-spark_faceflux

    .section .rodata
    .balign 16
absmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .balign 8
one:    .double 1.0
half:   .double 0.5
c2:     .double 2.0
c3:     .double 3.0
c4:     .double 4.0
c1312:  .double 1.0833333333333333
c025:   .double 0.25
c075:   .double 0.75
c085:   .double 0.85
c1e99:  .double 1e-99
c1e36:  .double 1e-36
c01:    .double 0.1
c03:    .double 0.3
c06:    .double 0.6
k2_6:   .double 0.3333333333333333
km7_6:  .double -1.1666666666666667
k11_6:  .double 1.8333333333333333
km1_6:  .double -0.16666666666666666
k5_6:   .double 0.8333333333333334

    .section .note.GNU-stack,"",@progbits
