# ni_faceflux - x86-64 SysV, GNU as (AT&T), SSE2 scalar
        .text

        .set TINY,  0
        .set SDENS, 8
        .set SPRES, 16
        .set CVISC, 24
        .set PREV,  32
        .set QM,    96
        .set QP,    160
        .set UL,    224
        .set UR,    264
        .set FL,    304
        .set FR,    344
        .set FF,    424
        .set OMF,   432
        .set SLV,   440
        .set SRV,   448
        .set FRAME, 456

# cons(q = sreg+0, u = rsp+doff)  clobbers xmm0-xmm4
.macro CONS sreg, doff
        movsd   (\sreg), %xmm0
        movsd   %xmm0, \doff(%rsp)
        movsd   8(\sreg), %xmm1
        movsd   16(\sreg), %xmm2
        movsd   24(\sreg), %xmm3
        movapd  %xmm0, %xmm4
        mulsd   %xmm1, %xmm4
        movsd   %xmm4, \doff+8(%rsp)
        movapd  %xmm0, %xmm4
        mulsd   %xmm2, %xmm4
        movsd   %xmm4, \doff+16(%rsp)
        movapd  %xmm0, %xmm4
        mulsd   %xmm3, %xmm4
        movsd   %xmm4, \doff+24(%rsp)
        mulsd   %xmm1, %xmm1
        mulsd   %xmm2, %xmm2
        mulsd   %xmm3, %xmm3
        addsd   %xmm2, %xmm1
        addsd   %xmm3, %xmm1
        movsd   .LC05(%rip), %xmm4
        mulsd   %xmm0, %xmm4
        mulsd   %xmm1, %xmm4
        addsd   48(\sreg), %xmm4
        movsd   %xmm4, \doff+32(%rsp)
.endm

# phys(q = rsp+qoff, u = rsp+uoff, f = rsp+foff)  clobbers xmm0-xmm2
.macro PHYS qoff, uoff, foff
        movsd   \qoff+8(%rsp), %xmm1
        movsd   \qoff+32(%rsp), %xmm2
        movsd   \uoff(%rsp), %xmm0
        mulsd   %xmm1, %xmm0
        movsd   %xmm0, \foff(%rsp)
        movsd   \uoff+8(%rsp), %xmm0
        mulsd   %xmm1, %xmm0
        addsd   %xmm2, %xmm0
        movsd   %xmm0, \foff+8(%rsp)
        movsd   \uoff+16(%rsp), %xmm0
        mulsd   %xmm1, %xmm0
        movsd   %xmm0, \foff+16(%rsp)
        movsd   \uoff+24(%rsp), %xmm0
        mulsd   %xmm1, %xmm0
        movsd   %xmm0, \foff+24(%rsp)
        movsd   \uoff+32(%rsp), %xmm0
        addsd   %xmm2, %xmm0
        mulsd   %xmm1, %xmm0
        movsd   %xmm0, \foff+32(%rsp)
.endm

# star + flux: F = f + bound*(us - u); contact in xmm13, pstar in xmm14
.macro STARF qoff, uoff, foff, bound
        movsd   \qoff+8(%rsp), %xmm1
        movapd  \bound, %xmm2
        subsd   %xmm1, %xmm2
        movapd  \bound, %xmm3
        subsd   %xmm13, %xmm3
        movsd   \qoff(%rsp), %xmm0
        mulsd   %xmm2, %xmm0
        divsd   %xmm3, %xmm0
        movapd  %xmm0, %xmm4
        mulsd   %xmm13, %xmm4
        subsd   \uoff(%rsp), %xmm0
        mulsd   \bound, %xmm0
        addsd   \foff(%rsp), %xmm0
        movsd   %xmm0, (%rbp)
        subsd   \uoff+8(%rsp), %xmm4
        mulsd   \bound, %xmm4
        addsd   \foff+8(%rsp), %xmm4
        movsd   %xmm4, 8(%rbp)
        movsd   \uoff+16(%rsp), %xmm0
        mulsd   %xmm2, %xmm0
        divsd   %xmm3, %xmm0
        subsd   \uoff+16(%rsp), %xmm0
        mulsd   \bound, %xmm0
        addsd   \foff+16(%rsp), %xmm0
        movsd   %xmm0, 16(%rbp)
        movsd   \uoff+24(%rsp), %xmm0
        mulsd   %xmm2, %xmm0
        divsd   %xmm3, %xmm0
        subsd   \uoff+24(%rsp), %xmm0
        mulsd   \bound, %xmm0
        addsd   \foff+24(%rsp), %xmm0
        movsd   %xmm0, 24(%rbp)
        movsd   \uoff+32(%rsp), %xmm0
        mulsd   %xmm2, %xmm0
        movapd  %xmm14, %xmm4
        mulsd   %xmm13, %xmm4
        addsd   %xmm4, %xmm0
        movsd   \qoff+32(%rsp), %xmm4
        mulsd   %xmm1, %xmm4
        subsd   %xmm4, %xmm0
        divsd   %xmm3, %xmm0
        subsd   \uoff+32(%rsp), %xmm0
        mulsd   \bound, %xmm0
        addsd   \foff+32(%rsp), %xmm0
        movsd   %xmm0, 32(%rbp)
.endm

        .globl  ni_faceflux
        .type   ni_faceflux, @function
ni_faceflux:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $FRAME, %rsp
        movsd   %xmm0, TINY(%rsp)
        movsd   %xmm1, SDENS(%rsp)
        movsd   %xmm2, SPRES(%rsp)
        movsd   %xmm3, CVISC(%rsp)
        movq    %rdi, %r12
        movq    %rsi, %r13
        movq    %rdx, %r14
        movq    %rcx, %r15
        movq    %r8, %rbp
        movq    $-1, %rbx

.Lmain:
        leaq    3(%rbx), %r11
        imulq   $56, %r11, %r11
        addq    %r13, %r11              # r11 = &Q(c,0)

        # ---- flattening ----
        movsd   88(%r11), %xmm0
        subsd   -24(%r11), %xmm0
        andpd   .LABS(%rip), %xmm0      # dp
        movsd   144(%r11), %xmm1
        subsd   -80(%r11), %xmm1
        andpd   .LABS(%rip), %xmm1      # dp2
        maxsd   .LCE99(%rip), %xmm1
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2            # b
        movsd   40(%r11), %xmm3
        mulsd   32(%r11), %xmm3
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4            # z
        movsd   .LC085(%rip), %xmm5
        subsd   %xmm2, %xmm5
        divsd   .LC01(%rip), %xmm5
        minsd   .LC1(%rip), %xmm5
        xorpd   %xmm6, %xmm6
        maxsd   %xmm6, %xmm5            # a
        movsd   .LC1(%rip), %xmm7       # f
        movsd   8(%r11), %xmm0
        ucomisd 64(%r11), %xmm0
        jbe     .Lnoflat
        movsd   .LC075(%rip), %xmm7
        subsd   %xmm4, %xmm7
        divsd   .LC05(%rip), %xmm7
        minsd   .LC1(%rip), %xmm7       # fz
        maxsd   %xmm7, %xmm5
        movapd  %xmm5, %xmm7
.Lnoflat:
        minsd   .LC1(%rip), %xmm7
        movsd   %xmm7, FF(%rsp)
        movsd   .LC1(%rip), %xmm0
        subsd   %xmm7, %xmm0
        movsd   %xmm0, OMF(%rsp)

        # ---- reconstruct ----
        movq    %r11, %r9
        xorq    %r10, %r10
.Lrec:
        movsd   -112(%r9), %xmm0
        movsd   -56(%r9), %xmm1
        movsd   (%r9), %xmm2
        movsd   56(%r9), %xmm3
        movsd   112(%r9), %xmm4
        # b1
        movapd  %xmm1, %xmm5
        addsd   %xmm1, %xmm5
        movapd  %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm2, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .LC1312(%rip), %xmm6
        movsd   .LC4(%rip), %xmm5
        mulsd   %xmm1, %xmm5
        movapd  %xmm0, %xmm7
        subsd   %xmm5, %xmm7
        movsd   .LC3(%rip), %xmm5
        mulsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .LC025(%rip), %xmm7
        addsd   %xmm7, %xmm6
        # b2
        movapd  %xmm2, %xmm5
        addsd   %xmm2, %xmm5
        movapd  %xmm1, %xmm7
        subsd   %xmm5, %xmm7
        addsd   %xmm3, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .LC1312(%rip), %xmm7
        movapd  %xmm1, %xmm5
        subsd   %xmm3, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   .LC025(%rip), %xmm5
        addsd   %xmm5, %xmm7
        # b3
        movapd  %xmm3, %xmm5
        addsd   %xmm3, %xmm5
        movapd  %xmm2, %xmm8
        subsd   %xmm5, %xmm8
        addsd   %xmm4, %xmm8
        mulsd   %xmm8, %xmm8
        mulsd   .LC1312(%rip), %xmm8
        movsd   .LC3(%rip), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   .LC4(%rip), %xmm9
        mulsd   %xmm3, %xmm9
        subsd   %xmm9, %xmm5
        addsd   %xmm4, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   .LC025(%rip), %xmm5
        addsd   %xmm5, %xmm8
        # tau
        movapd  %xmm6, %xmm9
        subsd   %xmm8, %xmm9
        andpd   .LABS(%rip), %xmm9
        movsd   .LCE36(%rip), %xmm5
        addsd   %xmm6, %xmm5
        movapd  %xmm9, %xmm6
        divsd   %xmm5, %xmm6
        addsd   .LC1(%rip), %xmm6
        movsd   .LCE36(%rip), %xmm5
        addsd   %xmm7, %xmm5
        movapd  %xmm9, %xmm7
        divsd   %xmm5, %xmm7
        addsd   .LC1(%rip), %xmm7
        movsd   .LCE36(%rip), %xmm5
        addsd   %xmm8, %xmm5
        movapd  %xmm9, %xmm8
        divsd   %xmm5, %xmm8
        addsd   .LC1(%rip), %xmm8
        # cp1
        movapd  %xmm0, %xmm10
        addsd   %xmm0, %xmm10
        movsd   .LC7(%rip), %xmm5
        mulsd   %xmm1, %xmm5
        subsd   %xmm5, %xmm10
        movsd   .LC11(%rip), %xmm5
        mulsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm10
        divsd   .LC6(%rip), %xmm10
        # cp2
        movsd   .LC5(%rip), %xmm11
        mulsd   %xmm2, %xmm11
        subsd   %xmm1, %xmm11
        movapd  %xmm3, %xmm5
        addsd   %xmm3, %xmm5
        addsd   %xmm5, %xmm11
        divsd   .LC6(%rip), %xmm11
        # cp3
        movapd  %xmm2, %xmm12
        addsd   %xmm2, %xmm12
        movsd   .LC5(%rip), %xmm5
        mulsd   %xmm3, %xmm5
        addsd   %xmm5, %xmm12
        subsd   %xmm4, %xmm12
        divsd   .LC6(%rip), %xmm12
        # up
        movsd   .LC01(%rip), %xmm13
        mulsd   %xmm6, %xmm13
        movsd   .LC06(%rip), %xmm14
        mulsd   %xmm7, %xmm14
        movsd   .LC03(%rip), %xmm15
        mulsd   %xmm8, %xmm15
        movapd  %xmm13, %xmm5
        addsd   %xmm14, %xmm5
        addsd   %xmm15, %xmm5
        divsd   %xmm5, %xmm13
        mulsd   %xmm10, %xmm13
        divsd   %xmm5, %xmm14
        mulsd   %xmm11, %xmm14
        divsd   %xmm5, %xmm15
        mulsd   %xmm12, %xmm15
        addsd   %xmm14, %xmm13
        addsd   %xmm15, %xmm13          # up
        # cm1
        movsd   .LC5(%rip), %xmm10
        mulsd   %xmm1, %xmm10
        subsd   %xmm0, %xmm10
        movapd  %xmm2, %xmm5
        addsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm10
        divsd   .LC6(%rip), %xmm10
        # cm2
        movapd  %xmm1, %xmm11
        addsd   %xmm1, %xmm11
        movsd   .LC5(%rip), %xmm5
        mulsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm11
        subsd   %xmm3, %xmm11
        divsd   .LC6(%rip), %xmm11
        # cm3
        movsd   .LC11(%rip), %xmm12
        mulsd   %xmm2, %xmm12
        movsd   .LC7(%rip), %xmm5
        mulsd   %xmm3, %xmm5
        subsd   %xmm5, %xmm12
        movapd  %xmm4, %xmm5
        addsd   %xmm4, %xmm5
        addsd   %xmm5, %xmm12
        divsd   .LC6(%rip), %xmm12
        # um
        mulsd   .LC03(%rip), %xmm6
        mulsd   .LC06(%rip), %xmm7
        mulsd   .LC01(%rip), %xmm8
        movapd  %xmm6, %xmm5
        addsd   %xmm7, %xmm5
        addsd   %xmm8, %xmm5
        divsd   %xmm5, %xmm6
        mulsd   %xmm10, %xmm6
        divsd   %xmm5, %xmm7
        mulsd   %xmm11, %xmm7
        divsd   %xmm5, %xmm8
        mulsd   %xmm12, %xmm8
        addsd   %xmm7, %xmm6
        addsd   %xmm8, %xmm6            # um
        # flatten blend
        movsd   OMF(%rsp), %xmm5
        mulsd   %xmm2, %xmm5
        mulsd   FF(%rsp), %xmm6
        addsd   %xmm5, %xmm6
        mulsd   FF(%rsp), %xmm13
        addsd   %xmm5, %xmm13
        movapd  %xmm13, %xmm9
        subsd   %xmm2, %xmm9
        movapd  %xmm2, %xmm10
        subsd   %xmm6, %xmm10
        mulsd   %xmm10, %xmm9
        xorpd   %xmm10, %xmm10
        ucomisd %xmm9, %xmm10
        jb      .Lkeep
        movapd  %xmm2, %xmm6
        movapd  %xmm2, %xmm13
.Lkeep:
        movsd   %xmm6, QM(%rsp,%r10,8)
        movsd   %xmm13, QP(%rsp,%r10,8)
        addq    $8, %r9
        incq    %r10
        cmpq    $7, %r10
        jl      .Lrec

        # clamps
        movsd   SDENS(%rsp), %xmm0
        maxsd   QM(%rsp), %xmm0
        movsd   %xmm0, QM(%rsp)
        movsd   SPRES(%rsp), %xmm0
        maxsd   QM+32(%rsp), %xmm0
        movsd   %xmm0, QM+32(%rsp)
        movsd   SDENS(%rsp), %xmm0
        maxsd   QP(%rsp), %xmm0
        movsd   %xmm0, QP(%rsp)
        movsd   SPRES(%rsp), %xmm0
        maxsd   QP+32(%rsp), %xmm0
        movsd   %xmm0, QP+32(%rsp)

        testq   %rbx, %rbx
        js      .Lcopy

        # ---- riemann(prevp, qm) ----
        xorl    %r10d, %r10d
        testq   %r15, %r15
        jz      .Lhset
        cmpq    $0, (%r14,%rbx,8)
        jne     .Lhone
        cmpq    $0, 8(%r14,%rbx,8)
        je      .Lhset
.Lhone:
        movl    $1, %r10d
.Lhset:
        movsd   PREV(%rsp), %xmm0
        minsd   QM(%rsp), %xmm0
        minsd   PREV+32(%rsp), %xmm0
        minsd   QM+32(%rsp), %xmm0
        movsd   TINY(%rsp), %xmm1
        ucomisd %xmm0, %xmm1
        ja      .Lzero

        movsd   PREV+40(%rsp), %xmm2
        mulsd   PREV+32(%rsp), %xmm2
        divsd   PREV(%rsp), %xmm2
        sqrtsd  %xmm2, %xmm2            # al
        movsd   QM+40(%rsp), %xmm3
        mulsd   QM+32(%rsp), %xmm3
        divsd   QM(%rsp), %xmm3
        sqrtsd  %xmm3, %xmm3            # ar
        movsd   PREV+8(%rsp), %xmm4
        subsd   %xmm2, %xmm4
        movsd   QM+8(%rsp), %xmm5
        subsd   %xmm3, %xmm5
        minsd   %xmm5, %xmm4            # sl
        movsd   PREV+8(%rsp), %xmm6
        addsd   %xmm2, %xmm6
        movsd   QM+8(%rsp), %xmm7
        addsd   %xmm3, %xmm7
        maxsd   %xmm7, %xmm6            # sr
        movsd   %xmm4, SLV(%rsp)
        movsd   %xmm6, SRV(%rsp)

        leaq    PREV(%rsp), %rax
        CONS    %rax, UL
        leaq    QM(%rsp), %rax
        CONS    %rax, UR
        PHYS    PREV, UL, FL
        PHYS    QM, UR, FR

        movsd   SLV(%rsp), %xmm8
        movsd   SRV(%rsp), %xmm9
        xorpd   %xmm10, %xmm10
        testl   %r10d, %r10d
        jz      .Lhllc
        # HLL
        ucomisd %xmm10, %xmm8
        ja      .LuseL
        ucomisd %xmm9, %xmm10
        ja      .LuseR
        movapd  %xmm9, %xmm11
        subsd   %xmm8, %xmm11
        movapd  %xmm9, %xmm12
        mulsd   %xmm8, %xmm12
        xorq    %rcx, %rcx
.Lhllv:
        movsd   FL(%rsp,%rcx), %xmm0
        mulsd   %xmm9, %xmm0
        movsd   FR(%rsp,%rcx), %xmm1
        mulsd   %xmm8, %xmm1
        subsd   %xmm1, %xmm0
        movsd   UR(%rsp,%rcx), %xmm1
        subsd   UL(%rsp,%rcx), %xmm1
        mulsd   %xmm12, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm11, %xmm0
        movsd   %xmm0, (%rbp,%rcx)
        addq    $8, %rcx
        cmpq    $40, %rcx
        jl      .Lhllv
        jmp     .Lrdone

.Lhllc:
        ucomisd %xmm10, %xmm8
        jae     .LuseL
        ucomisd %xmm9, %xmm10
        ja      .LuseR
        movapd  %xmm8, %xmm11
        subsd   PREV+8(%rsp), %xmm11
        mulsd   PREV(%rsp), %xmm11      # lm
        movapd  %xmm9, %xmm12
        subsd   QM+8(%rsp), %xmm12
        mulsd   QM(%rsp), %xmm12        # rm
        movapd  %xmm12, %xmm13
        mulsd   QM+8(%rsp), %xmm13
        movapd  %xmm11, %xmm0
        mulsd   PREV+8(%rsp), %xmm0
        subsd   %xmm0, %xmm13
        addsd   PREV+32(%rsp), %xmm13
        subsd   QM+32(%rsp), %xmm13
        movapd  %xmm12, %xmm0
        subsd   %xmm11, %xmm0
        divsd   %xmm0, %xmm13           # contact
        movapd  %xmm13, %xmm14
        subsd   PREV+8(%rsp), %xmm14
        mulsd   %xmm11, %xmm14
        addsd   PREV+32(%rsp), %xmm14   # pstar
        ucomisd %xmm10, %xmm13
        jae     .LstarL
        STARF   QM, UR, FR, %xmm9
        jmp     .Lrdone
.LstarL:
        STARF   PREV, UL, FL, %xmm8
        jmp     .Lrdone

.LuseL:
        movups  FL(%rsp), %xmm0
        movups  %xmm0, (%rbp)
        movups  FL+16(%rsp), %xmm0
        movups  %xmm0, 16(%rbp)
        movsd   FL+32(%rsp), %xmm0
        movsd   %xmm0, 32(%rbp)
        jmp     .Lrdone
.LuseR:
        movups  FR(%rsp), %xmm0
        movups  %xmm0, (%rbp)
        movups  FR+16(%rsp), %xmm0
        movups  %xmm0, 16(%rbp)
        movsd   FR+32(%rsp), %xmm0
        movsd   %xmm0, 32(%rbp)
        jmp     .Lrdone
.Lzero:
        xorpd   %xmm0, %xmm0
        movups  %xmm0, (%rbp)
        movups  %xmm0, 16(%rbp)
        movsd   %xmm0, 32(%rbp)

.Lrdone:
        # ---- artificial viscosity ----
        movsd   CVISC(%rsp), %xmm5
        xorpd   %xmm6, %xmm6
        ucomisd %xmm6, %xmm5
        jp      .Ldovisc
        je      .Lnovisc
.Ldovisc:
        movsd   -48(%r11), %xmm5
        subsd   8(%r11), %xmm5
        maxsd   %xmm6, %xmm5
        mulsd   CVISC(%rsp), %xmm5      # nu
        leaq    -56(%r11), %rax
        CONS    %rax, UL
        CONS    %r11, UR
        xorq    %rcx, %rcx
.Lviscv:
        movsd   UL(%rsp,%rcx), %xmm0
        subsd   UR(%rsp,%rcx), %xmm0
        mulsd   %xmm5, %xmm0
        addsd   (%rbp,%rcx), %xmm0
        movsd   %xmm0, (%rbp,%rcx)
        addq    $8, %rcx
        cmpq    $40, %rcx
        jl      .Lviscv
.Lnovisc:
        addq    $40, %rbp

.Lcopy:
        movups  QP(%rsp), %xmm0
        movups  %xmm0, PREV(%rsp)
        movups  QP+16(%rsp), %xmm0
        movups  %xmm0, PREV+16(%rsp)
        movups  QP+32(%rsp), %xmm0
        movups  %xmm0, PREV+32(%rsp)
        movsd   QP+48(%rsp), %xmm0
        movsd   %xmm0, PREV+48(%rsp)

        incq    %rbx
        cmpq    %r12, %rbx
        jle     .Lmain

        addq    $FRAME, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   ni_faceflux, .-ni_faceflux

        .section .rodata
        .align  16
.LABS:  .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.LC1:   .double 1.0
.LC3:   .double 3.0
.LC4:   .double 4.0
.LC5:   .double 5.0
.LC6:   .double 6.0
.LC7:   .double 7.0
.LC11:  .double 11.0
.LC1312: .quad  0x3FF1555555555555
.LC025: .double 0.25
.LCE36: .double 1e-36
.LCE99: .double 1e-99
.LC01:  .double 0.1
.LC06:  .double 0.6
.LC03:  .double 0.3
.LC085: .double 0.85
.LC075: .double 0.75
.LC05:  .double 0.5

        .section .note.GNU-stack,"",@progbits
