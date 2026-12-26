# -------------------------------------------------------------------------
# ni_faceflux -- x86-64 assembly (SSE2), GNU assembler, AT&T syntax
#
# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                  double tiny, double smalldens, double smallpres,
#                  double cvisc, double *flux);
#
# Stack frame (offsets from %rbp):
#    -48 n, -56 q, -64 shock, -72 hybrid, -80 tiny, -88 smalldens,
#   -96 smallpres, -104 cvisc, -112 flux
#  prevp[i] = -168 + 8i   qm[i] = -224 + 8i   qp[i] = -280 + 8i
#  ul[i]    = -320 + 8i   ur[i] = -360 + 8i
#  fl[i]    = -400 + 8i   fr[i] = -440 + 8i
#  us[i]    = -480 + 8i    u[i] = -520 + 8i
#  tmp[k]   = -528 - 8k (k = 0..39)
#      tmp0..tmp4   s0..s4
#      tmp5..tmp10  cp1,cp2,cp3,cm1,cm2,cm3
#      tmp11..tmp13 b1,b2,b3   tmp14 tau   tmp15 up   tmp16 um   tmp17 f
#      tmp18 sl   tmp19 sr   tmp20 hll   tmp21 contact   tmp22 pstar
#      tmp23 lm   tmp24 rm   tmp25 numer  tmp26 denom  tmp27 nu
# -------------------------------------------------------------------------

        .text

# ---- cons(q, u)  :  A* = q fields, B* = u[0..4] ------------------------
        .macro CONS A0,A1,A2,A3,A6,B0,B1,B2,B3,B4
        movsd   \A0,%xmm0
        movsd   %xmm0,\B0
        mulsd   \A1,%xmm0
        movsd   %xmm0,\B1
        movsd   \A0,%xmm0
        mulsd   \A2,%xmm0
        movsd   %xmm0,\B2
        movsd   \A0,%xmm0
        mulsd   \A3,%xmm0
        movsd   %xmm0,\B3
        movsd   .LC05(%rip),%xmm0
        mulsd   \A0,%xmm0
        movsd   \A1,%xmm1
        mulsd   \A1,%xmm1
        movsd   \A2,%xmm2
        mulsd   \A2,%xmm2
        addsd   %xmm2,%xmm1
        movsd   \A3,%xmm2
        mulsd   \A3,%xmm2
        addsd   %xmm2,%xmm1
        mulsd   %xmm1,%xmm0
        addsd   \A6,%xmm0
        movsd   %xmm0,\B4
        .endm

# ---- phys(q, u, f) ----------------------------------------------------
        .macro PHYS Q1,Q4,U0,U1,U2,U3,U4,F0,F1,F2,F3,F4
        movsd   \Q1,%xmm0
        movsd   \U0,%xmm1
        mulsd   %xmm0,%xmm1
        movsd   %xmm1,\F0
        movsd   \U1,%xmm1
        mulsd   %xmm0,%xmm1
        addsd   \Q4,%xmm1
        movsd   %xmm1,\F1
        movsd   \U2,%xmm1
        mulsd   %xmm0,%xmm1
        movsd   %xmm1,\F2
        movsd   \U3,%xmm1
        mulsd   %xmm0,%xmm1
        movsd   %xmm1,\F3
        movsd   \U4,%xmm1
        addsd   \Q4,%xmm1
        mulsd   %xmm0,%xmm1
        movsd   %xmm1,\F4
        .endm

        .p2align 4
        .globl  ni_faceflux
        .type   ni_faceflux,@function
ni_faceflux:
        pushq   %rbp
        movq    %rsp,%rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $856,%rsp

        # ---- save parameters -----------------------------------------
        movq    %rdi,-48(%rbp)              # n
        movq    %rsi,-56(%rbp)              # q
        movq    %rdx,-64(%rbp)              # shock
        movq    %rcx,-72(%rbp)              # hybrid
        movsd   %xmm0,-80(%rbp)             # tiny
        movsd   %xmm1,-88(%rbp)             # smalldens
        movsd   %xmm2,-96(%rbp)             # smallpres
        movsd   %xmm3,-104(%rbp)            # cvisc
        movq    %r8,-112(%rbp)              # flux

        movq    %rsi,%r14                   # r14 = q
        movq    %rdx,%r15                   # r15 = shock
        movq    %rdi,%r13                   # r13 = n
        movq    %r8,%rbx                    # rbx = flux

        movq    $-1,%r12                    # c = -1

# =========================== main loop ==================================
.Lloop:
        cmpq    %r13,%r12                   # if (c > n) break
        jg      .Ldone

        imulq   $56,%r12,%rax
        leaq    168(%r14,%rax),%r10         # r10 = &Q(c, 0)

        # ------------------ flattening(q, c) --------------------------
        movsd   88(%r10),%xmm0              # Q(c+1,PRES)
        subsd   -24(%r10),%xmm0             # - Q(c-1,PRES)
        andpd   .Labs(%rip),%xmm0           # dp
        movsd   144(%r10),%xmm1             # Q(c+2,PRES)
        subsd   -80(%r10),%xmm1             # - Q(c-2,PRES)
        andpd   .Labs(%rip),%xmm1           # dp2
        movsd   .LC1e99(%rip),%xmm2
        maxsd   %xmm1,%xmm2                 # max(dp2, 1e-99)
        movsd   %xmm0,%xmm3
        divsd   %xmm2,%xmm3                 # b
        movsd   40(%r10),%xmm2              # Q(c,GAMC)
        mulsd   32(%r10),%xmm2              # * Q(c,PRES)
        movsd   %xmm0,%xmm4
        divsd   %xmm2,%xmm4                 # z
        movsd   .LC085(%rip),%xmm5
        subsd   %xmm3,%xmm5                 # 0.85 - b
        divsd   .LC010(%rip),%xmm5          # / 0.10 -> a
        minsd   .LC1(%rip),%xmm5
        maxsd   .LC0(%rip),%xmm5            # a clamped to [0,1]
        movsd   .LC1(%rip),%xmm7            # f = 1.0
        movsd   64(%r10),%xmm2              # Q(c+1,VELX)
        ucomisd 8(%r10),%xmm2               # ? Q(c,VELX)
        jp      .Lflat_done
        jae     .Lflat_done                 # not (Q(c+1,VELX) < Q(c,VELX))
        movsd   .LC075(%rip),%xmm6
        subsd   %xmm4,%xmm6                 # 0.75 - z
        divsd   .LC050(%rip),%xmm6          # fz
        minsd   .LC1(%rip),%xmm6            # fz = min(fz,1)
        movsd   %xmm5,%xmm7
        maxsd   %xmm6,%xmm7                 # f = max(a, fz)
.Lflat_done:
        minsd   .LC1(%rip),%xmm7            # f = min(f,1)
        movsd   %xmm7,-664(%rbp)            # tmp17 = f

        # ------------- reconstruct(q, c, f, ...) ----------------------
        xorl    %ecx,%ecx                   # v = 0
.Lvloop:
        movsd   -112(%r10,%rcx,8),%xmm0
        movsd   %xmm0,-528(%rbp)            # s0 = Q(c-2,v)
        movsd   -56(%r10,%rcx,8),%xmm0
        movsd   %xmm0,-536(%rbp)            # s1 = Q(c-1,v)
        movsd   (%r10,%rcx,8),%xmm0
        movsd   %xmm0,-544(%rbp)            # s2 = Q(c,v)
        movsd   56(%r10,%rcx,8),%xmm0
        movsd   %xmm0,-552(%rbp)            # s3 = Q(c+1,v)
        movsd   112(%r10,%rcx,8),%xmm0
        movsd   %xmm0,-560(%rbp)            # s4 = Q(c+2,v)

        # cp1 = (2*s0 - 7*s1 + 11*s2)/6
        movsd   .LC2(%rip),%xmm5
        mulsd   -528(%rbp),%xmm5
        movsd   .LC7(%rip),%xmm6
        mulsd   -536(%rbp),%xmm6
        subsd   %xmm6,%xmm5
        movsd   .LC11(%rip),%xmm6
        mulsd   -544(%rbp),%xmm6
        addsd   %xmm6,%xmm5
        divsd   .LC6(%rip),%xmm5
        movsd   %xmm5,-568(%rbp)            # cp1

        # cp2 = (-s1 + 5*s2 + 2*s3)/6
        movsd   -536(%rbp),%xmm5
        xorpd   .Lneg(%rip),%xmm5           # -s1
        movsd   .LC5(%rip),%xmm6
        mulsd   -544(%rbp),%xmm6
        addsd   %xmm6,%xmm5
        movsd   .LC2(%rip),%xmm6
        mulsd   -552(%rbp),%xmm6
        addsd   %xmm6,%xmm5
        divsd   .LC6(%rip),%xmm5
        movsd   %xmm5,-576(%rbp)            # cp2

        # cp3 = (2*s2 + 5*s3 - s4)/6
        movsd   .LC2(%rip),%xmm5
        mulsd   -544(%rbp),%xmm5
        movsd   .LC5(%rip),%xmm6
        mulsd   -552(%rbp),%xmm6
        addsd   %xmm6,%xmm5
        subsd   -560(%rbp),%xmm5
        divsd   .LC6(%rip),%xmm5
        movsd   %xmm5,-584(%rbp)            # cp3

        # cm1 = (-s0 + 5*s1 + 2*s2)/6
        movsd   -528(%rbp),%xmm5
        xorpd   .Lneg(%rip),%xmm5           # -s0
        movsd   .LC5(%rip),%xmm6
        mulsd   -536(%rbp),%xmm6
        addsd   %xmm6,%xmm5
        movsd   .LC2(%rip),%xmm6
        mulsd   -544(%rbp),%xmm6
        addsd   %xmm6,%xmm5
        divsd   .LC6(%rip),%xmm5
        movsd   %xmm5,-592(%rbp)            # cm1

        # cm2 = (2*s1 + 5*s2 - s3)/6
        movsd   .LC2(%rip),%xmm5
        mulsd   -536(%rbp),%xmm5
        movsd   .LC5(%rip),%xmm6
        mulsd   -544(%rbp),%xmm6
        addsd   %xmm6,%xmm5
        subsd   -552(%rbp),%xmm5
        divsd   .LC6(%rip),%xmm5
        movsd   %xmm5,-600(%rbp)            # cm2

        # cm3 = (11*s2 - 7*s3 + 2*s4)/6
        movsd   .LC11(%rip),%xmm5
        mulsd   -544(%rbp),%xmm5
        movsd   .LC7(%rip),%xmm6
        mulsd   -552(%rbp),%xmm6
        subsd   %xmm6,%xmm5
        movsd   .LC2(%rip),%xmm6
        mulsd   -560(%rbp),%xmm6
        addsd   %xmm6,%xmm5
        divsd   .LC6(%rip),%xmm5
        movsd   %xmm5,-608(%rbp)            # cm3

        # b1
        movsd   -528(%rbp),%xmm5
        movsd   .LC2(%rip),%xmm6
        mulsd   -536(%rbp),%xmm6
        subsd   %xmm6,%xmm5
        addsd   -544(%rbp),%xmm5            # t
        mulsd   %xmm5,%xmm5
        movsd   .LC1312(%rip),%xmm6
        mulsd   %xmm5,%xmm6
        movsd   -528(%rbp),%xmm7
        movsd   .LC4(%rip),%xmm8
        mulsd   -536(%rbp),%xmm8
        subsd   %xmm8,%xmm7
        movsd   .LC3(%rip),%xmm8
        mulsd   -544(%rbp),%xmm8
        addsd   %xmm8,%xmm7                 # u
        mulsd   %xmm7,%xmm7
        mulsd   .LC025(%rip),%xmm7
        addsd   %xmm7,%xmm6
        movsd   %xmm6,-616(%rbp)            # b1

        # b2
        movsd   -536(%rbp),%xmm5
        movsd   .LC2(%rip),%xmm6
        mulsd   -544(%rbp),%xmm6
        subsd   %xmm6,%xmm5
        addsd   -552(%rbp),%xmm5            # t
        mulsd   %xmm5,%xmm5
        movsd   .LC1312(%rip),%xmm6
        mulsd   %xmm5,%xmm6
        movsd   -536(%rbp),%xmm7
        subsd   -552(%rbp),%xmm7            # u = s1 - s3
        mulsd   %xmm7,%xmm7
        mulsd   .LC025(%rip),%xmm7
        addsd   %xmm7,%xmm6
        movsd   %xmm6,-624(%rbp)            # b2

        # b3
        movsd   -544(%rbp),%xmm5
        movsd   .LC2(%rip),%xmm6
        mulsd   -552(%rbp),%xmm6
        subsd   %xmm6,%xmm5
        addsd   -560(%rbp),%xmm5            # t
        mulsd   %xmm5,%xmm5
        movsd   .LC1312(%rip),%xmm6
        mulsd   %xmm5,%xmm6
        movsd   .LC3(%rip),%xmm7
        mulsd   -544(%rbp),%xmm7
        movsd   .LC4(%rip),%xmm8
        mulsd   -552(%rbp),%xmm8
        subsd   %xmm8,%xmm7
        addsd   -560(%rbp),%xmm7            # u
        mulsd   %xmm7,%xmm7
        mulsd   .LC025(%rip),%xmm7
        addsd   %xmm7,%xmm6
        movsd   %xmm6,-632(%rbp)            # b3

        # tau = |b1 - b3|
        movsd   -616(%rbp),%xmm5
        subsd   -632(%rbp),%xmm5
        andpd   .Labs(%rip),%xmm5
        movsd   %xmm5,-640(%rbp)            # tau

        # b1 = 1.0 + tau/(b1+1e-36)
        movsd   -616(%rbp),%xmm5
        addsd   .LC1e36(%rip),%xmm5
        movsd   -640(%rbp),%xmm6
        divsd   %xmm5,%xmm6
        addsd   .LC1(%rip),%xmm6
        movsd   %xmm6,-616(%rbp)
        # b2
        movsd   -624(%rbp),%xmm5
        addsd   .LC1e36(%rip),%xmm5
        movsd   -640(%rbp),%xmm6
        divsd   %xmm5,%xmm6
        addsd   .LC1(%rip),%xmm6
        movsd   %xmm6,-624(%rbp)
        # b3
        movsd   -632(%rbp),%xmm5
        addsd   .LC1e36(%rip),%xmm5
        movsd   -640(%rbp),%xmm6
        divsd   %xmm5,%xmm6
        addsd   .LC1(%rip),%xmm6
        movsd   %xmm6,-632(%rbp)

        # up  (w = 0.1,0.6,0.3)
        movsd   .LC01(%rip),%xmm5
        mulsd   -616(%rbp),%xmm5            # w1
        movsd   .LC06(%rip),%xmm6
        mulsd   -624(%rbp),%xmm6            # w2
        movsd   .LC03(%rip),%xmm7
        mulsd   -632(%rbp),%xmm7            # w3
        movsd   %xmm5,%xmm8
        addsd   %xmm6,%xmm8
        addsd   %xmm7,%xmm8                 # sum
        divsd   %xmm8,%xmm5
        mulsd   -568(%rbp),%xmm5
        movsd   %xmm6,%xmm9
        divsd   %xmm8,%xmm9
        mulsd   -576(%rbp),%xmm9
        addsd   %xmm9,%xmm5
        movsd   %xmm7,%xmm9
        divsd   %xmm8,%xmm9
        mulsd   -584(%rbp),%xmm9
        addsd   %xmm9,%xmm5
        movsd   %xmm5,-648(%rbp)            # up

        # um  (w = 0.3,0.6,0.1)
        movsd   .LC03(%rip),%xmm5
        mulsd   -616(%rbp),%xmm5
        movsd   .LC06(%rip),%xmm6
        mulsd   -624(%rbp),%xmm6
        movsd   .LC01(%rip),%xmm7
        mulsd   -632(%rbp),%xmm7
        movsd   %xmm5,%xmm8
        addsd   %xmm6,%xmm8
        addsd   %xmm7,%xmm8
        divsd   %xmm8,%xmm5
        mulsd   -592(%rbp),%xmm5
        movsd   %xmm6,%xmm9
        divsd   %xmm8,%xmm9
        mulsd   -600(%rbp),%xmm9
        addsd   %xmm9,%xmm5
        movsd   %xmm7,%xmm9
        divsd   %xmm8,%xmm9
        mulsd   -608(%rbp),%xmm9
        addsd   %xmm9,%xmm5
        movsd   %xmm5,-656(%rbp)            # um

        # um = f*um + (1-f)*s2
        movsd   -664(%rbp),%xmm0            # f
        movsd   %xmm0,%xmm1
        mulsd   -656(%rbp),%xmm1
        movsd   .LC1(%rip),%xmm2
        subsd   %xmm0,%xmm2
        mulsd   -544(%rbp),%xmm2
        addsd   %xmm2,%xmm1
        movsd   %xmm1,-656(%rbp)            # um
        # up = f*up + (1-f)*s2
        movsd   -664(%rbp),%xmm0
        movsd   %xmm0,%xmm1
        mulsd   -648(%rbp),%xmm1
        movsd   .LC1(%rip),%xmm2
        subsd   %xmm0,%xmm2
        mulsd   -544(%rbp),%xmm2
        addsd   %xmm2,%xmm1
        movsd   %xmm1,-648(%rbp)            # up

        # if ((up-s2)*(s2-um) <= 0) { um = up = s2; }
        movsd   -648(%rbp),%xmm0
        subsd   -544(%rbp),%xmm0
        movsd   -544(%rbp),%xmm1
        subsd   -656(%rbp),%xmm1
        mulsd   %xmm1,%xmm0
        xorpd   %xmm2,%xmm2
        ucomisd %xmm2,%xmm0
        jp      .Lnoclamp                   # NaN -> condition false
        ja      .Lnoclamp                   # product > 0
        movsd   -544(%rbp),%xmm0
        movsd   %xmm0,-656(%rbp)
        movsd   %xmm0,-648(%rbp)
.Lnoclamp:
        movsd   -656(%rbp),%xmm0
        movsd   %xmm0,-224(%rbp,%rcx,8)     # qm[v] = um
        movsd   -648(%rbp),%xmm0
        movsd   %xmm0,-280(%rbp,%rcx,8)     # qp[v] = up

        incl    %ecx
        cmpl    $7,%ecx
        jl      .Lvloop

        # ---- floor of density / pressure -----------------------------
        movsd   -224(%rbp),%xmm0            # qm[DENS]
        ucomisd -88(%rbp),%xmm0
        jp      .Lqf1
        jae     .Lqf1
        movsd   -88(%rbp),%xmm0
        movsd   %xmm0,-224(%rbp)
.Lqf1:
        movsd   -192(%rbp),%xmm0            # qm[PRES]
        ucomisd -96(%rbp),%xmm0
        jp      .Lqf2
        jae     .Lqf2
        movsd   -96(%rbp),%xmm0
        movsd   %xmm0,-192(%rbp)
.Lqf2:
        movsd   -280(%rbp),%xmm0            # qp[DENS]
        ucomisd -88(%rbp),%xmm0
        jp      .Lqf3
        jae     .Lqf3
        movsd   -88(%rbp),%xmm0
        movsd   %xmm0,-280(%rbp)
.Lqf3:
        movsd   -248(%rbp),%xmm0            # qp[PRES]
        ucomisd -96(%rbp),%xmm0
        jp      .Lqf4
        jae     .Lqf4
        movsd   -96(%rbp),%xmm0
        movsd   %xmm0,-248(%rbp)
.Lqf4:

        # ------------------ flux update (c >= 0) ---------------------
        testq   %r12,%r12
        js      .Lskipflux

        imulq   $40,%r12,%r11
        addq    %rbx,%r11                   # r11 = F = flux + 5*c

        # hll flag = hybrid && (shock[c] || shock[c+1])
        xorl    %eax,%eax
        movq    -72(%rbp),%rdx
        testq   %rdx,%rdx
        je      .Lhll_set
        movq    (%r15,%r12,8),%rdx
        testq   %rdx,%rdx
        jne     .Lhll_one
        movq    8(%r15,%r12,8),%rdx
        testq   %rdx,%rdx
        je      .Lhll_set
.Lhll_one:
        movl    $1,%eax
.Lhll_set:
        movq    %rax,-688(%rbp)             # tmp20 = hll

        # --------------- riemann(prevp, qm, hll, tiny, F) ------------
        # m = min(L[0],R[0],L[4],R[4])
        movsd   -168(%rbp),%xmm0
        minsd   -224(%rbp),%xmm0
        minsd   -136(%rbp),%xmm0
        minsd   -192(%rbp),%xmm0
        ucomisd -80(%rbp),%xmm0             # m ? tiny
        jp      .Lr_ok
        jb      .Lr_zero
.Lr_ok:
        # al = sqrt(L[GAMC]*L[PRES]/L[DENS])
        movsd   -128(%rbp),%xmm2
        mulsd   -136(%rbp),%xmm2
        divsd   -168(%rbp),%xmm2
        sqrtsd  %xmm2,%xmm2                 # al
        # ar = sqrt(R[GAMC]*R[PRES]/R[DENS])
        movsd   -184(%rbp),%xmm3
        mulsd   -192(%rbp),%xmm3
        divsd   -224(%rbp),%xmm3
        sqrtsd  %xmm3,%xmm3                 # ar
        # sl
        movsd   -160(%rbp),%xmm4
        subsd   %xmm2,%xmm4
        movsd   -216(%rbp),%xmm5
        subsd   %xmm3,%xmm5
        minsd   %xmm5,%xmm4
        movsd   %xmm4,-672(%rbp)            # sl
        # sr
        movsd   -160(%rbp),%xmm4
        addsd   %xmm2,%xmm4
        movsd   -216(%rbp),%xmm5
        addsd   %xmm3,%xmm5
        maxsd   %xmm5,%xmm4
        movsd   %xmm4,-680(%rbp)            # sr

        # cons(L, ul), cons(R, ur)
        CONS -168(%rbp),-160(%rbp),-152(%rbp),-144(%rbp),-120(%rbp),-320(%rbp),-312(%rbp),-304(%rbp),-296(%rbp),-288(%rbp)
        CONS -224(%rbp),-216(%rbp),-208(%rbp),-200(%rbp),-176(%rbp),-360(%rbp),-352(%rbp),-344(%rbp),-336(%rbp),-328(%rbp)

        # phys(L, ul, fl), phys(R, ur, fr)
        PHYS -160(%rbp),-136(%rbp),-320(%rbp),-312(%rbp),-304(%rbp),-296(%rbp),-288(%rbp),-400(%rbp),-392(%rbp),-384(%rbp),-376(%rbp),-368(%rbp)
        PHYS -216(%rbp),-192(%rbp),-360(%rbp),-352(%rbp),-344(%rbp),-336(%rbp),-328(%rbp),-440(%rbp),-432(%rbp),-424(%rbp),-416(%rbp),-408(%rbp)

        cmpq    $0,-688(%rbp)
        jne     .Lhll_branch

        # -------- non-HLL branch --------
        movsd   -672(%rbp),%xmm0            # sl
        ucomisd .LC0(%rip),%xmm0
        jp      .Lnl_mid
        jae     .Lcopy_fl                   # sl >= 0
.Lnl_mid:
        movsd   -680(%rbp),%xmm0            # sr
        ucomisd .LC0(%rip),%xmm0
        jp      .Lstar_region
        jb      .Lcopy_fr                   # sr < 0
        jmp     .Lstar_region

        # -------- HLL branch --------
.Lhll_branch:
        movsd   -672(%rbp),%xmm0            # sl
        ucomisd .LC0(%rip),%xmm0
        jp      .Lhll_mid
        ja      .Lcopy_fl                   # sl > 0
.Lhll_mid:
        movsd   -680(%rbp),%xmm0            # sr
        ucomisd .LC0(%rip),%xmm0
        jp      .Lhll_comb
        jb      .Lcopy_fr                   # sr < 0
.Lhll_comb:
        movsd   -680(%rbp),%xmm10           # sr
        movsd   -672(%rbp),%xmm11           # sl
        movsd   %xmm10,%xmm12
        subsd   %xmm11,%xmm12               # sr - sl
        movsd   %xmm10,%xmm13
        mulsd   %xmm11,%xmm13               # sr*sl
        xorl    %ecx,%ecx
.Lhll_v:
        movsd   -400(%rbp,%rcx,8),%xmm0     # fl[v]
        mulsd   %xmm10,%xmm0
        movsd   -440(%rbp,%rcx,8),%xmm1     # fr[v]
        mulsd   %xmm11,%xmm1
        subsd   %xmm1,%xmm0
        movsd   -360(%rbp,%rcx,8),%xmm2     # ur[v]
        subsd   -320(%rbp,%rcx,8),%xmm2     # - ul[v]
        mulsd   %xmm13,%xmm2
        addsd   %xmm2,%xmm0
        divsd   %xmm12,%xmm0
        movsd   %xmm0,(%r11,%rcx,8)
        incl    %ecx
        cmpl    $5,%ecx
        jl      .Lhll_v
        jmp     .Lriem_done

        # -------- star region (exact Riemann path) --------
.Lstar_region:
        # lm = L[DENS]*(sl - L[VELX])
        movsd   -672(%rbp),%xmm0
        subsd   -160(%rbp),%xmm0
        mulsd   -168(%rbp),%xmm0
        movsd   %xmm0,-712(%rbp)            # lm
        # rm = R[DENS]*(sr - R[VELX])
        movsd   -680(%rbp),%xmm0
        subsd   -216(%rbp),%xmm0
        mulsd   -224(%rbp),%xmm0
        movsd   %xmm0,-720(%rbp)            # rm
        # contact = (rm*R[VELX] - lm*L[VELX] + L[PRES] - R[PRES])/(rm - lm)
        movsd   -720(%rbp),%xmm0
        mulsd   -216(%rbp),%xmm0
        movsd   -712(%rbp),%xmm1
        mulsd   -160(%rbp),%xmm1
        subsd   %xmm1,%xmm0
        addsd   -136(%rbp),%xmm0
        subsd   -192(%rbp),%xmm0
        movsd   -720(%rbp),%xmm1
        subsd   -712(%rbp),%xmm1
        divsd   %xmm1,%xmm0                 # contact
        movsd   %xmm0,-696(%rbp)            # contact
        # pstar = lm*(contact - L[VELX]) + L[PRES]
        movsd   %xmm0,%xmm1
        subsd   -160(%rbp),%xmm1
        mulsd   -712(%rbp),%xmm1
        addsd   -136(%rbp),%xmm1
        movsd   %xmm1,-704(%rbp)            # pstar

        ucomisd .LC0(%rip),%xmm0            # contact ? 0.0
        jp      .LstarR
        jb      .LstarR

        # star(L, ul, sl, contact, pstar, us)
.LstarL:
        movsd   -672(%rbp),%xmm0            # bound = sl
        subsd   -160(%rbp),%xmm0            # numer
        movsd   %xmm0,-728(%rbp)
        movsd   -672(%rbp),%xmm1            # bound
        subsd   -696(%rbp),%xmm1            # denom
        movsd   %xmm1,-736(%rbp)
        movsd   -168(%rbp),%xmm2            # L[DENS]
        mulsd   -728(%rbp),%xmm2
        divsd   -736(%rbp),%xmm2
        movsd   %xmm2,-480(%rbp)            # us[0]
        movsd   -304(%rbp),%xmm3            # ul[2]
        mulsd   -728(%rbp),%xmm3
        divsd   -736(%rbp),%xmm3
        movsd   %xmm3,-464(%rbp)            # us[2]
        movsd   -296(%rbp),%xmm3            # ul[3]
        mulsd   -728(%rbp),%xmm3
        divsd   -736(%rbp),%xmm3
        movsd   %xmm3,-456(%rbp)            # us[3]
        movsd   %xmm2,%xmm3
        mulsd   -696(%rbp),%xmm3
        movsd   %xmm3,-472(%rbp)            # us[1]
        movsd   -288(%rbp),%xmm4            # ul[4]
        mulsd   -728(%rbp),%xmm4
        movsd   -704(%rbp),%xmm5            # pstar
        mulsd   -696(%rbp),%xmm5
        addsd   %xmm5,%xmm4
        movsd   -136(%rbp),%xmm5            # L[PRES]
        mulsd   -160(%rbp),%xmm5            # * un
        subsd   %xmm5,%xmm4
        divsd   -736(%rbp),%xmm4
        movsd   %xmm4,-448(%rbp)            # us[4]
        # F[v] = fl[v] + sl*(us[v]-ul[v])
        movsd   -672(%rbp),%xmm10
        xorl    %ecx,%ecx
.Lst_v:
        movsd   -480(%rbp,%rcx,8),%xmm0
        subsd   -320(%rbp,%rcx,8),%xmm0
        mulsd   %xmm10,%xmm0
        addsd   -400(%rbp,%rcx,8),%xmm0
        movsd   %xmm0,(%r11,%rcx,8)
        incl    %ecx
        cmpl    $5,%ecx
        jl      .Lst_v
        jmp     .Lriem_done

        # star(R, ur, sr, contact, pstar, us)
.LstarR:
        movsd   -680(%rbp),%xmm0            # bound = sr
        subsd   -216(%rbp),%xmm0            # numer
        movsd   %xmm0,-728(%rbp)
        movsd   -680(%rbp),%xmm1            # bound
        subsd   -696(%rbp),%xmm1            # denom
        movsd   %xmm1,-736(%rbp)
        movsd   -224(%rbp),%xmm2            # R[DENS]
        mulsd   -728(%rbp),%xmm2
        divsd   -736(%rbp),%xmm2
        movsd   %xmm2,-480(%rbp)            # us[0]
        movsd   -344(%rbp),%xmm3            # ur[2]
        mulsd   -728(%rbp),%xmm3
        divsd   -736(%rbp),%xmm3
        movsd   %xmm3,-464(%rbp)            # us[2]
        movsd   -336(%rbp),%xmm3            # ur[3]
        mulsd   -728(%rbp),%xmm3
        divsd   -736(%rbp),%xmm3
        movsd   %xmm3,-456(%rbp)            # us[3]
        movsd   %xmm2,%xmm3
        mulsd   -696(%rbp),%xmm3
        movsd   %xmm3,-472(%rbp)            # us[1]
        movsd   -328(%rbp),%xmm4            # ur[4]
        mulsd   -728(%rbp),%xmm4
        movsd   -704(%rbp),%xmm5            # pstar
        mulsd   -696(%rbp),%xmm5
        addsd   %xmm5,%xmm4
        movsd   -192(%rbp),%xmm5            # R[PRES]
        mulsd   -216(%rbp),%xmm5            # * un
        subsd   %xmm5,%xmm4
        divsd   -736(%rbp),%xmm4
        movsd   %xmm4,-448(%rbp)            # us[4]
        # F[v] = fr[v] + sr*(us[v]-ur[v])
        movsd   -680(%rbp),%xmm10
        xorl    %ecx,%ecx
.LstR_v:
        movsd   -480(%rbp,%rcx,8),%xmm0
        subsd   -360(%rbp,%rcx,8),%xmm0
        mulsd   %xmm10,%xmm0
        addsd   -440(%rbp,%rcx,8),%xmm0
        movsd   %xmm0,(%r11,%rcx,8)
        incl    %ecx
        cmpl    $5,%ecx
        jl      .LstR_v
        jmp     .Lriem_done

        # F = fl
.Lcopy_fl:
        xorl    %ecx,%ecx
.Lcf:
        movsd   -400(%rbp,%rcx,8),%xmm0
        movsd   %xmm0,(%r11,%rcx,8)
        incl    %ecx
        cmpl    $5,%ecx
        jl      .Lcf
        jmp     .Lriem_done

        # F = fr
.Lcopy_fr:
        xorl    %ecx,%ecx
.Lcfr:
        movsd   -440(%rbp,%rcx,8),%xmm0
        movsd   %xmm0,(%r11,%rcx,8)
        incl    %ecx
        cmpl    $5,%ecx
        jl      .Lcfr
        jmp     .Lriem_done

        # F = 0
.Lr_zero:
        xorpd   %xmm0,%xmm0
        movsd   %xmm0,(%r11)
        movsd   %xmm0,8(%r11)
        movsd   %xmm0,16(%r11)
        movsd   %xmm0,24(%r11)
        movsd   %xmm0,32(%r11)
        jmp     .Lriem_done

.Lriem_done:
        # ------------------ artificial viscosity ---------------------
        movsd   -104(%rbp),%xmm0            # cvisc
        ucomisd .LC0(%rip),%xmm0
        jp      .Lvisc_do
        je      .Lskipvisc                  # cvisc == 0 -> skip
.Lvisc_do:
        movsd   -48(%r10),%xmm0             # a[VELX], a = &Q(c-1,0)
        subsd   8(%r10),%xmm0               # - b[VELX], b = &Q(c,0)
        xorpd   %xmm1,%xmm1
        ucomisd %xmm1,%xmm0                 # d ? 0.0
        jbe     .Lcv_zero                   # d <= 0 (or unordered) -> 0
        jmp     .Lcv_have
.Lcv_zero:
        xorpd   %xmm0,%xmm0
.Lcv_have:
        mulsd   -104(%rbp),%xmm0            # nu = cvisc * max(d,0)
        movsd   %xmm0,-744(%rbp)            # nu

        # ua = cons(a), ub = cons(b)
        CONS -56(%r10),-48(%r10),-40(%r10),-32(%r10),-8(%r10),-520(%rbp),-512(%rbp),-504(%rbp),-496(%rbp),-488(%rbp)
        CONS 0(%r10),8(%r10),16(%r10),24(%r10),48(%r10),-360(%rbp),-352(%rbp),-344(%rbp),-336(%rbp),-328(%rbp)

        movsd   -520(%rbp),%xmm0
        subsd   -360(%rbp),%xmm0
        mulsd   -744(%rbp),%xmm0
        addsd   %xmm0,(%r11)
        movsd   -512(%rbp),%xmm0
        subsd   -352(%rbp),%xmm0
        mulsd   -744(%rbp),%xmm0
        addsd   %xmm0,8(%r11)
        movsd   -504(%rbp),%xmm0
        subsd   -344(%rbp),%xmm0
        mulsd   -744(%rbp),%xmm0
        addsd   %xmm0,16(%r11)
        movsd   -496(%rbp),%xmm0
        subsd   -336(%rbp),%xmm0
        mulsd   -744(%rbp),%xmm0
        addsd   %xmm0,24(%r11)
        movsd   -488(%rbp),%xmm0
        subsd   -328(%rbp),%xmm0
        mulsd   -744(%rbp),%xmm0
        addsd   %xmm0,32(%r11)
.Lskipvisc:
.Lskipflux:
        # ---- prevp = qp ---------------------------------------------
        movsd   -280(%rbp),%xmm0
        movsd   %xmm0,-168(%rbp)
        movsd   -272(%rbp),%xmm0
        movsd   %xmm0,-160(%rbp)
        movsd   -264(%rbp),%xmm0
        movsd   %xmm0,-152(%rbp)
        movsd   -256(%rbp),%xmm0
        movsd   %xmm0,-144(%rbp)
        movsd   -248(%rbp),%xmm0
        movsd   %xmm0,-136(%rbp)
        movsd   -240(%rbp),%xmm0
        movsd   %xmm0,-128(%rbp)
        movsd   -232(%rbp),%xmm0
        movsd   %xmm0,-120(%rbp)

        addq    $1,%r12
        jmp     .Lloop

.Ldone:
        addq    $856,%rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   ni_faceflux,.-ni_faceflux

        .section .rodata
        .align 16
.Labs:
        .quad   0x7fffffffffffffff
        .quad   0x0000000000000000
.Lneg:
        .quad   0x8000000000000000
        .quad   0x0000000000000000
        .align 8
.LC0:    .double 0.0
.LC1:    .double 1.0
.LC2:    .double 2.0
.LC3:    .double 3.0
.LC4:    .double 4.0
.LC5:    .double 5.0
.LC6:    .double 6.0
.LC7:    .double 7.0
.LC11:   .double 11.0
.LC05:   .double 0.5
.LC025:  .double 0.25
.LC1312: .quad   0x3ff5555555555555
.LC1e36: .double 1e-36
.LC1e99: .double 1e-99
.LC01:   .double 0.1
.LC03:   .double 0.3
.LC06:   .double 0.6
.LC010:  .double 0.1
.LC050:  .double 0.5
.LC075:  .double 0.75
.LC085:  .double 0.85
