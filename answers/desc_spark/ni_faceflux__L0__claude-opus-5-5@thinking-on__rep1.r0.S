# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                  double tiny, double smalldens, double smallpres,
#                  double cvisc, double *flux)
#
# Register use:
#   rbx = c            r12 = n          r13 = q
#   r14 = shock        r15 = hybrid     rbp = &flux[5*c]
#   r9  = &Q(c, 0)

        .text

# cons(state at \st) -> u at \u      (clobbers xmm0-xmm2)
.macro CONS st, u
        movsd   (\st), %xmm0
        movsd   %xmm0, (\u)
        movsd   8(\st), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 8(\u)
        movsd   16(\st), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 16(\u)
        movsd   24(\st), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 24(\u)
        movsd   8(\st), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   16(\st), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   24(\st), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   .LHALF(%rip), %xmm2
        mulsd   %xmm0, %xmm2
        mulsd   %xmm2, %xmm1
        addsd   48(\st), %xmm1
        movsd   %xmm1, 32(\u)
.endm

# phys(state \st, u \u) -> f at \f    (clobbers xmm0-xmm1)
.macro PHYS st, u, f
        movsd   8(\st), %xmm0
        movsd   (\u), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, (\f)
        movsd   8(\u), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   32(\st), %xmm1
        movsd   %xmm1, 8(\f)
        movsd   16(\u), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 16(\f)
        movsd   24(\u), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 24(\f)
        movsd   32(\u), %xmm1
        addsd   32(\st), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 32(\f)
.endm

# star state + flux: F = f + bound*(us - u); contact xmm10, pstar xmm11
.macro STARFLUX st, u, f, bound
        movsd   \bound, %xmm1
        subsd   8(\st), %xmm1           # numer
        movsd   \bound, %xmm2
        subsd   %xmm10, %xmm2           # denom
        movsd   (\st), %xmm3
        mulsd   %xmm1, %xmm3
        divsd   %xmm2, %xmm3            # us0
        movsd   16(\u), %xmm4
        mulsd   %xmm1, %xmm4
        divsd   %xmm2, %xmm4            # us2
        movsd   24(\u), %xmm5
        mulsd   %xmm1, %xmm5
        divsd   %xmm2, %xmm5            # us3
        movsd   %xmm3, %xmm6
        mulsd   %xmm10, %xmm6           # us1
        movsd   32(\u), %xmm0
        mulsd   %xmm1, %xmm0
        movsd   %xmm11, %xmm13
        mulsd   %xmm10, %xmm13
        addsd   %xmm13, %xmm0
        movsd   32(\st), %xmm13
        mulsd   8(\st), %xmm13
        subsd   %xmm13, %xmm0
        divsd   %xmm2, %xmm0            # us4
        subsd   (\u), %xmm3
        mulsd   \bound, %xmm3
        addsd   (\f), %xmm3
        movsd   %xmm3, (%rbp)
        subsd   8(\u), %xmm6
        mulsd   \bound, %xmm6
        addsd   8(\f), %xmm6
        movsd   %xmm6, 8(%rbp)
        subsd   16(\u), %xmm4
        mulsd   \bound, %xmm4
        addsd   16(\f), %xmm4
        movsd   %xmm4, 16(%rbp)
        subsd   24(\u), %xmm5
        mulsd   \bound, %xmm5
        addsd   24(\f), %xmm5
        movsd   %xmm5, 24(%rbp)
        subsd   32(\u), %xmm0
        mulsd   \bound, %xmm0
        addsd   32(\f), %xmm0
        movsd   %xmm0, 32(%rbp)
.endm

        .set PREVP, 0
        .set QM, 64
        .set QP, 128
        .set TINY, 192
        .set SDENS, 200
        .set SPRES, 208
        .set CVISC, 216
        .set UL, 224
        .set UR, 264
        .set FL, 304
        .set FR, 344
        .set UA, 424
        .set UB, 464

        .globl  ni_faceflux
        .type   ni_faceflux, @function
ni_faceflux:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $512, %rsp

        movq    %rdi, %r12
        movq    %rsi, %r13
        movq    %rdx, %r14
        movq    %rcx, %r15
        movq    %r8, %rbp
        movsd   %xmm0, TINY(%rsp)
        movsd   %xmm1, SDENS(%rsp)
        movsd   %xmm2, SPRES(%rsp)
        movsd   %xmm3, CVISC(%rsp)

        movq    $-1, %rbx
        leaq    112(%r13), %r9          # &Q(-1,0)

.Lcell:
        # ---------------- flattening ----------------
        movsd   88(%r9), %xmm0
        subsd   -24(%r9), %xmm0
        andpd   .LABS(%rip), %xmm0      # dp
        movsd   144(%r9), %xmm1
        subsd   -80(%r9), %xmm1
        andpd   .LABS(%rip), %xmm1      # dp2
        maxsd   .LE99(%rip), %xmm1
        movsd   %xmm0, %xmm2
        divsd   %xmm1, %xmm2            # b
        movsd   40(%r9), %xmm3
        mulsd   32(%r9), %xmm3
        movsd   %xmm0, %xmm4
        divsd   %xmm3, %xmm4            # z
        movsd   .L085(%rip), %xmm5
        subsd   %xmm2, %xmm5
        divsd   .L010(%rip), %xmm5
        minsd   .LONE(%rip), %xmm5
        xorpd   %xmm6, %xmm6
        maxsd   %xmm6, %xmm5            # a
        movsd   .LONE(%rip), %xmm15
        movsd   8(%r9), %xmm0
        ucomisd 64(%r9), %xmm0
        jbe     .Lnoshk
        movsd   .L075(%rip), %xmm7
        subsd   %xmm4, %xmm7
        divsd   .LHALF(%rip), %xmm7
        minsd   .LONE(%rip), %xmm7
        maxsd   %xmm7, %xmm5
        movsd   %xmm5, %xmm15
.Lnoshk:
        minsd   .LONE(%rip), %xmm15     # f
        movsd   .LONE(%rip), %xmm14
        subsd   %xmm15, %xmm14          # 1-f

        # ---------------- reconstruct ----------------
        xorl    %eax, %eax
.Lrv:
        leaq    (%r9,%rax), %r10
        movsd   -112(%r10), %xmm0
        movsd   -56(%r10), %xmm1
        movsd   (%r10), %xmm2
        movsd   56(%r10), %xmm3
        movsd   112(%r10), %xmm4
        # b1
        movsd   %xmm1, %xmm8
        addsd   %xmm1, %xmm8
        movsd   %xmm0, %xmm5
        subsd   %xmm8, %xmm5
        addsd   %xmm2, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   .LK1312(%rip), %xmm5
        movsd   %xmm1, %xmm8
        mulsd   .LFOUR(%rip), %xmm8
        movsd   %xmm0, %xmm9
        subsd   %xmm8, %xmm9
        movsd   %xmm2, %xmm8
        mulsd   .LTHREE(%rip), %xmm8
        addsd   %xmm8, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   .LQUART(%rip), %xmm9
        addsd   %xmm9, %xmm5
        # b2
        movsd   %xmm2, %xmm8
        addsd   %xmm2, %xmm8
        movsd   %xmm1, %xmm6
        subsd   %xmm8, %xmm6
        addsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .LK1312(%rip), %xmm6
        movsd   %xmm1, %xmm9
        subsd   %xmm3, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   .LQUART(%rip), %xmm9
        addsd   %xmm9, %xmm6
        # b3
        movsd   %xmm3, %xmm8
        addsd   %xmm3, %xmm8
        movsd   %xmm2, %xmm7
        subsd   %xmm8, %xmm7
        addsd   %xmm4, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .LK1312(%rip), %xmm7
        movsd   %xmm2, %xmm9
        mulsd   .LTHREE(%rip), %xmm9
        movsd   %xmm3, %xmm8
        mulsd   .LFOUR(%rip), %xmm8
        subsd   %xmm8, %xmm9
        addsd   %xmm4, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   .LQUART(%rip), %xmm9
        addsd   %xmm9, %xmm7
        # tau
        movsd   %xmm5, %xmm8
        subsd   %xmm7, %xmm8
        andpd   .LABS(%rip), %xmm8
        addsd   .LE36(%rip), %xmm5
        movsd   %xmm8, %xmm9
        divsd   %xmm5, %xmm9
        addsd   .LONE(%rip), %xmm9
        movsd   %xmm9, %xmm5
        addsd   .LE36(%rip), %xmm6
        movsd   %xmm8, %xmm9
        divsd   %xmm6, %xmm9
        addsd   .LONE(%rip), %xmm9
        movsd   %xmm9, %xmm6
        addsd   .LE36(%rip), %xmm7
        movsd   %xmm8, %xmm9
        divsd   %xmm7, %xmm9
        addsd   .LONE(%rip), %xmm9
        movsd   %xmm9, %xmm7
        # up weights
        movsd   %xmm5, %xmm8
        mulsd   .LC01(%rip), %xmm8
        movsd   %xmm6, %xmm9
        mulsd   .LC06(%rip), %xmm9
        movsd   %xmm7, %xmm10
        mulsd   .LC03(%rip), %xmm10
        movsd   %xmm8, %xmm11
        addsd   %xmm9, %xmm11
        addsd   %xmm10, %xmm11
        divsd   %xmm11, %xmm8
        divsd   %xmm11, %xmm9
        divsd   %xmm11, %xmm10
        # cp1
        movsd   %xmm0, %xmm12
        addsd   %xmm0, %xmm12
        movsd   %xmm1, %xmm13
        mulsd   .LSEVEN(%rip), %xmm13
        subsd   %xmm13, %xmm12
        movsd   %xmm2, %xmm13
        mulsd   .LELEVEN(%rip), %xmm13
        addsd   %xmm13, %xmm12
        divsd   .LSIX(%rip), %xmm12
        mulsd   %xmm12, %xmm8
        # cp2
        movsd   %xmm2, %xmm12
        mulsd   .LFIVE(%rip), %xmm12
        subsd   %xmm1, %xmm12
        movsd   %xmm3, %xmm13
        addsd   %xmm3, %xmm13
        addsd   %xmm13, %xmm12
        divsd   .LSIX(%rip), %xmm12
        mulsd   %xmm12, %xmm9
        addsd   %xmm9, %xmm8
        # cp3
        movsd   %xmm2, %xmm12
        addsd   %xmm2, %xmm12
        movsd   %xmm3, %xmm13
        mulsd   .LFIVE(%rip), %xmm13
        addsd   %xmm13, %xmm12
        subsd   %xmm4, %xmm12
        divsd   .LSIX(%rip), %xmm12
        mulsd   %xmm12, %xmm10
        addsd   %xmm10, %xmm8           # up
        # um weights
        mulsd   .LC03(%rip), %xmm5
        mulsd   .LC06(%rip), %xmm6
        mulsd   .LC01(%rip), %xmm7
        movsd   %xmm5, %xmm9
        addsd   %xmm6, %xmm9
        addsd   %xmm7, %xmm9
        divsd   %xmm9, %xmm5
        divsd   %xmm9, %xmm6
        divsd   %xmm9, %xmm7
        # cm1
        movsd   %xmm1, %xmm10
        mulsd   .LFIVE(%rip), %xmm10
        subsd   %xmm0, %xmm10
        movsd   %xmm2, %xmm11
        addsd   %xmm2, %xmm11
        addsd   %xmm11, %xmm10
        divsd   .LSIX(%rip), %xmm10
        mulsd   %xmm10, %xmm5
        # cm2
        movsd   %xmm1, %xmm10
        addsd   %xmm1, %xmm10
        movsd   %xmm2, %xmm11
        mulsd   .LFIVE(%rip), %xmm11
        addsd   %xmm11, %xmm10
        subsd   %xmm3, %xmm10
        divsd   .LSIX(%rip), %xmm10
        mulsd   %xmm10, %xmm6
        addsd   %xmm6, %xmm5
        # cm3
        movsd   %xmm2, %xmm10
        mulsd   .LELEVEN(%rip), %xmm10
        movsd   %xmm3, %xmm11
        mulsd   .LSEVEN(%rip), %xmm11
        subsd   %xmm11, %xmm10
        movsd   %xmm4, %xmm11
        addsd   %xmm4, %xmm11
        addsd   %xmm11, %xmm10
        divsd   .LSIX(%rip), %xmm10
        mulsd   %xmm10, %xmm7
        addsd   %xmm7, %xmm5            # um
        # flattening blend
        mulsd   %xmm15, %xmm5
        movsd   %xmm2, %xmm10
        mulsd   %xmm14, %xmm10
        addsd   %xmm10, %xmm5
        mulsd   %xmm15, %xmm8
        addsd   %xmm10, %xmm8
        # monotonicity
        movsd   %xmm8, %xmm10
        subsd   %xmm2, %xmm10
        movsd   %xmm2, %xmm11
        subsd   %xmm5, %xmm11
        mulsd   %xmm11, %xmm10
        xorpd   %xmm12, %xmm12
        ucomisd %xmm10, %xmm12
        jb      .Lkeep
        movsd   %xmm2, %xmm5
        movsd   %xmm2, %xmm8
.Lkeep:
        movsd   %xmm5, QM(%rsp,%rax)
        movsd   %xmm8, QP(%rsp,%rax)
        addq    $8, %rax
        cmpq    $56, %rax
        jne     .Lrv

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

        # ---------------- riemann ----------------
        movsd   PREVP(%rsp), %xmm0
        minsd   QM(%rsp), %xmm0
        minsd   PREVP+32(%rsp), %xmm0
        minsd   QM+32(%rsp), %xmm0
        movsd   TINY(%rsp), %xmm1
        ucomisd %xmm0, %xmm1
        ja      .Lzero

        movsd   PREVP+40(%rsp), %xmm1
        mulsd   PREVP+32(%rsp), %xmm1
        divsd   PREVP(%rsp), %xmm1
        sqrtsd  %xmm1, %xmm1            # al
        movsd   QM+40(%rsp), %xmm2
        mulsd   QM+32(%rsp), %xmm2
        divsd   QM(%rsp), %xmm2
        sqrtsd  %xmm2, %xmm2            # ar
        movsd   PREVP+8(%rsp), %xmm3
        subsd   %xmm1, %xmm3
        movsd   QM+8(%rsp), %xmm4
        subsd   %xmm2, %xmm4
        movsd   %xmm3, %xmm8
        minsd   %xmm4, %xmm8            # sl
        movsd   PREVP+8(%rsp), %xmm5
        addsd   %xmm1, %xmm5
        movsd   QM+8(%rsp), %xmm6
        addsd   %xmm2, %xmm6
        movsd   %xmm5, %xmm9
        maxsd   %xmm6, %xmm9            # sr

        leaq    PREVP(%rsp), %r10
        leaq    UL(%rsp), %r11
        CONS    %r10, %r11
        leaq    FL(%rsp), %rax
        PHYS    %r10, %r11, %rax
        leaq    QM(%rsp), %r10
        leaq    UR(%rsp), %r11
        CONS    %r10, %r11
        leaq    FR(%rsp), %rax
        PHYS    %r10, %r11, %rax

        xorpd   %xmm7, %xmm7
        testq   %r15, %r15
        jz      .Lhllc
        cmpq    $0, (%r14,%rbx,8)
        jne     .Lhll
        cmpq    $0, 8(%r14,%rbx,8)
        jne     .Lhll
        jmp     .Lhllc

.Lhll:
        ucomisd %xmm7, %xmm8
        ja      .Lcopyfl
        ucomisd %xmm9, %xmm7
        ja      .Lcopyfr
        movsd   %xmm9, %xmm10
        mulsd   %xmm8, %xmm10           # sr*sl
        movsd   %xmm9, %xmm11
        subsd   %xmm8, %xmm11           # sr-sl
        xorl    %eax, %eax
.Lhllv:
        movsd   FL(%rsp,%rax), %xmm0
        mulsd   %xmm9, %xmm0
        movsd   FR(%rsp,%rax), %xmm1
        mulsd   %xmm8, %xmm1
        subsd   %xmm1, %xmm0
        movsd   UR(%rsp,%rax), %xmm1
        subsd   UL(%rsp,%rax), %xmm1
        mulsd   %xmm10, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm11, %xmm0
        movsd   %xmm0, (%rbp,%rax)
        addq    $8, %rax
        cmpq    $40, %rax
        jne     .Lhllv
        jmp     .Lvisc

.Lhllc:
        ucomisd %xmm7, %xmm8
        jae     .Lcopyfl
        ucomisd %xmm9, %xmm7
        ja      .Lcopyfr
        movsd   %xmm8, %xmm12
        subsd   PREVP+8(%rsp), %xmm12
        mulsd   PREVP(%rsp), %xmm12     # lm
        movsd   %xmm9, %xmm13
        subsd   QM+8(%rsp), %xmm13
        mulsd   QM(%rsp), %xmm13        # rm
        movsd   %xmm13, %xmm10
        mulsd   QM+8(%rsp), %xmm10
        movsd   %xmm12, %xmm0
        mulsd   PREVP+8(%rsp), %xmm0
        subsd   %xmm0, %xmm10
        addsd   PREVP+32(%rsp), %xmm10
        subsd   QM+32(%rsp), %xmm10
        movsd   %xmm13, %xmm0
        subsd   %xmm12, %xmm0
        divsd   %xmm0, %xmm10           # contact
        movsd   %xmm10, %xmm11
        subsd   PREVP+8(%rsp), %xmm11
        mulsd   %xmm12, %xmm11
        addsd   PREVP+32(%rsp), %xmm11  # pstar
        ucomisd %xmm7, %xmm10
        jb      .Lrstar
        leaq    PREVP(%rsp), %r10
        leaq    UL(%rsp), %r11
        leaq    FL(%rsp), %rax
        STARFLUX %r10, %r11, %rax, %xmm8
        jmp     .Lvisc
.Lrstar:
        leaq    QM(%rsp), %r10
        leaq    UR(%rsp), %r11
        leaq    FR(%rsp), %rax
        STARFLUX %r10, %r11, %rax, %xmm9
        jmp     .Lvisc

.Lcopyfl:
        xorl    %eax, %eax
.Lcfl:
        movsd   FL(%rsp,%rax), %xmm0
        movsd   %xmm0, (%rbp,%rax)
        addq    $8, %rax
        cmpq    $40, %rax
        jne     .Lcfl
        jmp     .Lvisc

.Lcopyfr:
        xorl    %eax, %eax
.Lcfr:
        movsd   FR(%rsp,%rax), %xmm0
        movsd   %xmm0, (%rbp,%rax)
        addq    $8, %rax
        cmpq    $40, %rax
        jne     .Lcfr
        jmp     .Lvisc

.Lzero:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, (%rbp)
        movsd   %xmm0, 8(%rbp)
        movsd   %xmm0, 16(%rbp)
        movsd   %xmm0, 24(%rbp)
        movsd   %xmm0, 32(%rbp)

        # ---------------- viscosity ----------------
.Lvisc:
        movsd   CVISC(%rsp), %xmm3
        xorpd   %xmm7, %xmm7
        ucomisd %xmm7, %xmm3
        jp      .Ldovisc
        je      .Lnovisc
.Ldovisc:
        movsd   -48(%r9), %xmm8
        subsd   8(%r9), %xmm8
        maxsd   %xmm7, %xmm8
        mulsd   %xmm3, %xmm8            # nu
        leaq    -56(%r9), %r10
        leaq    UA(%rsp), %r11
        CONS    %r10, %r11
        movq    %r9, %r10
        leaq    UB(%rsp), %r11
        CONS    %r10, %r11
        xorl    %eax, %eax
.Lviscv:
        movsd   UA(%rsp,%rax), %xmm0
        subsd   UB(%rsp,%rax), %xmm0
        mulsd   %xmm8, %xmm0
        addsd   (%rbp,%rax), %xmm0
        movsd   %xmm0, (%rbp,%rax)
        addq    $8, %rax
        cmpq    $40, %rax
        jne     .Lviscv
.Lnovisc:
        addq    $40, %rbp

.Lcopy:
        movups  QP(%rsp), %xmm0
        movups  %xmm0, PREVP(%rsp)
        movups  QP+16(%rsp), %xmm0
        movups  %xmm0, PREVP+16(%rsp)
        movups  QP+32(%rsp), %xmm0
        movups  %xmm0, PREVP+32(%rsp)
        movsd   QP+48(%rsp), %xmm0
        movsd   %xmm0, PREVP+48(%rsp)

        addq    $56, %r9
        incq    %rbx
        cmpq    %r12, %rbx
        jle     .Lcell

        addq    $512, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   ni_faceflux, .-ni_faceflux

        .section .rodata
        .balign 16
.LABS:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.LK1312: .quad 0x3FF1555555555555
.LONE:   .double 1.0
.LHALF:  .double 0.5
.LQUART: .double 0.25
.LTHREE: .double 3.0
.LFOUR:  .double 4.0
.LFIVE:  .double 5.0
.LSIX:   .double 6.0
.LSEVEN: .double 7.0
.LELEVEN: .double 11.0
.LC01:   .double 0.1
.LC03:   .double 0.3
.LC06:   .double 0.6
.L010:   .double 0.10
.L085:   .double 0.85
.L075:   .double 0.75
.LE36:   .double 1e-36
.LE99:   .double 1e-99

        .section .note.GNU-stack,"",@progbits
