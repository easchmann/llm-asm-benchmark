/* ------------------------------------------------------------------
 * ni_faceflux -- x86-64 assembly (GNU assembler, AT&T syntax)
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres,
 *                  double cvisc, double *flux);
 *
 * Fix over the previous attempt: the artificial-viscosity update used
 * `addsd %xmm0,(%r11)` (ADDSD has no memory destination); it is now done
 * as load / add / store.
 *
 * Stack frame (offsets from %rbp):
 *    -48 n  -56 q  -64 shock  -72 hybrid  -80 tiny  -88 smalldens
 *    -96 smallpres  -104 cvisc  -112 flux
 *    prevp[i] = -168 + 8i   qm[i] = -224 + 8i   qp[i] = -280 + 8i
 *    ul[i] = -320 + 8i   ur[i] = -360 + 8i
 *    fl[i] = -400 + 8i   fr[i] = -440 + 8i
 *    us[i] = -480 + 8i   ua[i] = -520 + 8i   ub[i] = -560 + 8i
 *    s0..s4 = -568,-576,-584,-592,-600
 *    cp1..cp3 = -608,-616,-624    cm1..cm3 = -632,-640,-648
 *    b1,b2,b3 = -656,-664,-672    tau = -680
 *    up = -688  um = -696  f = -704  sl = -712  sr = -720
 *    hll = -728  contact = -736  pstar = -744  lm = -752  rm = -760
 *    numer = -768  denom = -776  nu = -784
 * ------------------------------------------------------------------ */

        .text

/* cons(q, u): A* = q fields (DENS,VELX,VELY,VELZ,RHOE), B* = u[0..4] */
        .macro CONS AD,AX,AY,AZ,AE,B0,B1,B2,B3,B4
        movsd   \AD,%xmm0
        movsd   %xmm0,\B0
        movsd   %xmm0,%xmm1
        mulsd   \AX,%xmm1
        movsd   %xmm1,\B1
        movsd   %xmm0,%xmm1
        mulsd   \AY,%xmm1
        movsd   %xmm1,\B2
        movsd   %xmm0,%xmm1
        mulsd   \AZ,%xmm1
        movsd   %xmm1,\B3
        movsd   .LC05(%rip),%xmm1
        mulsd   %xmm0,%xmm1
        movsd   \AX,%xmm2
        mulsd   \AX,%xmm2
        movsd   \AY,%xmm3
        mulsd   \AY,%xmm3
        addsd   %xmm3,%xmm2
        movsd   \AZ,%xmm3
        mulsd   \AZ,%xmm3
        addsd   %xmm3,%xmm2
        mulsd   %xmm2,%xmm1
        addsd   \AE,%xmm1
        movsd   %xmm1,\B4
        .endm

/* phys(q, u, f): QX = address of VELX, PP = address of PRES */
        .macro PHYS QX,PP,U0,U1,U2,U3,U4,F0,F1,F2,F3,F4
        movsd   \QX,%xmm0
        movsd   \U0,%xmm1
        mulsd   %xmm0,%xmm1
        movsd   %xmm1,\F0
        movsd   \U1,%xmm1
        mulsd   %xmm0,%xmm1
        addsd   \PP,%xmm1
        movsd   %xmm1,\F1
        movsd   \U2,%xmm1
        mulsd   %xmm0,%xmm1
        movsd   %xmm1,\F2
        movsd   \U3,%xmm1
        mulsd   %xmm0,%xmm1
        movsd   %xmm1,\F3
        movsd   \U4,%xmm1
        addsd   \PP,%xmm1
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
        subq    $808,%rsp

        movq    %rdi,-48(%rbp)
        movq    %rsi,-56(%rbp)
        movq    %rdx,-64(%rbp)
        movq    %rcx,-72(%rbp)
        movsd   %xmm0,-80(%rbp)
        movsd   %xmm1,-88(%rbp)
        movsd   %xmm2,-96(%rbp)
        movsd   %xmm3,-104(%rbp)
        movq    %r8,-112(%rbp)

        movq    %rsi,%r14              /* q */
        movq    %rdx,%r15              /* shock */
        movq    %rdi,%r13              /* n */
        movq    %r8,%rbx               /* flux */
        movq    $-1,%r12               /* c */

.Lloop:
        cmpq    %r13,%r12
        jg      .Ldone

        imulq   $56,%r12,%rax
        leaq    168(%r14,%rax),%r10    /* r10 = &Q(c,0) */

        /* ---------------- flattening(q, c) ---------------- */
        movsd   88(%r10),%xmm0
        subsd   -24(%r10),%xmm0
        andpd   .Labs(%rip),%xmm0
        movsd   144(%r10),%xmm1
        subsd   -80(%r10),%xmm1
        andpd   .Labs(%rip),%xmm1
        movsd   %xmm1,%xmm2
        maxsd   .LC1e99(%rip),%xmm2
        movsd   %xmm0,%xmm3
        divsd   %xmm2,%xmm3
        movsd   40(%r10),%xmm2
        mulsd   32(%r10),%xmm2
        movsd   %xmm0,%xmm4
        divsd   %xmm2,%xmm4
        movsd   .LC085(%rip),%xmm5
        subsd   %xmm3,%xmm5
        divsd   .LC01(%rip),%xmm5
        minsd   .LC1(%rip),%xmm5
        maxsd   .LC0(%rip),%xmm5
        movsd   .LC1(%rip),%xmm7
        movsd   64(%r10),%xmm2
        ucomisd 8(%r10),%xmm2
        jp      .Lflat_done
        jae     .Lflat_done
        movsd   .LC075(%rip),%xmm6
        subsd   %xmm4,%xmm6
        divsd   .LC05(%rip),%xmm6
        minsd   .LC1(%rip),%xmm6
        movsd   %xmm5,%xmm7
        maxsd   %xmm6,%xmm7
.Lflat_done:
        minsd   .LC1(%rip),%xmm7
        movsd   %xmm7,-704(%rbp)

        /* ---------------- reconstruct(q, c, f, ...) ---------------- */
        xorl    %ecx,%ecx
.Lvloop:
        movsd   -112(%r10,%rcx,8),%xmm0
        movsd   %xmm0,-568(%rbp)
        movsd   -56(%r10,%rcx,8),%xmm0
        movsd   %xmm0,-576(%rbp)
        movsd   0(%r10,%rcx,8),%xmm0
        movsd   %xmm0,-584(%rbp)
        movsd   56(%r10,%rcx,8),%xmm0
        movsd   %xmm0,-592(%rbp)
        movsd   112(%r10,%rcx,8),%xmm0
        movsd   %xmm0,-600(%rbp)

        movsd   .LC2(%rip),%xmm0
        mulsd   -568(%rbp),%xmm0
        movsd   .LC7(%rip),%xmm1
        mulsd   -576(%rbp),%xmm1
        subsd   %xmm1,%xmm0
        movsd   .LC11(%rip),%xmm1
        mulsd   -584(%rbp),%xmm1
        addsd   %xmm1,%xmm0
        divsd   .LC6(%rip),%xmm0
        movsd   %xmm0,-608(%rbp)

        movsd   -576(%rbp),%xmm0
        xorpd   .Lneg(%rip),%xmm0
        movsd   .LC5(%rip),%xmm1
        mulsd   -584(%rbp),%xmm1
        addsd   %xmm1,%xmm0
        movsd   .LC2(%rip),%xmm1
        mulsd   -592(%rbp),%xmm1
        addsd   %xmm1,%xmm0
        divsd   .LC6(%rip),%xmm0
        movsd   %xmm0,-616(%rbp)

        movsd   .LC2(%rip),%xmm0
        mulsd   -584(%rbp),%xmm0
        movsd   .LC5(%rip),%xmm1
        mulsd   -592(%rbp),%xmm1
        addsd   %xmm1,%xmm0
        subsd   -600(%rbp),%xmm0
        divsd   .LC6(%rip),%xmm0
        movsd   %xmm0,-624(%rbp)

        movsd   -568(%rbp),%xmm0
        xorpd   .Lneg(%rip),%xmm0
        movsd   .LC5(%rip),%xmm1
        mulsd   -576(%rbp),%xmm1
        addsd   %xmm1,%xmm0
        movsd   .LC2(%rip),%xmm1
        mulsd   -584(%rbp),%xmm1
        addsd   %xmm1,%xmm0
        divsd   .LC6(%rip),%xmm0
        movsd   %xmm0,-632(%rbp)

        movsd   .LC2(%rip),%xmm0
        mulsd   -576(%rbp),%xmm0
        movsd   .LC5(%rip),%xmm1
        mulsd   -584(%rbp),%xmm1
        addsd   %xmm1,%xmm0
        subsd   -592(%rbp),%xmm0
        divsd   .LC6(%rip),%xmm0
        movsd   %xmm0,-640(%rbp)

        movsd   .LC11(%rip),%xmm0
        mulsd   -584(%rbp),%xmm0
        movsd   .LC7(%rip),%xmm1
        mulsd   -592(%rbp),%xmm1
        subsd   %xmm1,%xmm0
        movsd   .LC2(%rip),%xmm1
        mulsd   -600(%rbp),%xmm1
        addsd   %xmm1,%xmm0
        divsd   .LC6(%rip),%xmm0
        movsd   %xmm0,-648(%rbp)

        movsd   -568(%rbp),%xmm0
        movsd   .LC2(%rip),%xmm1
        mulsd   -576(%rbp),%xmm1
        subsd   %xmm1,%xmm0
        addsd   -584(%rbp),%xmm0
        movsd   %xmm0,%xmm1
        mulsd   %xmm0,%xmm1
        mulsd   .LC1312(%rip),%xmm1
        movsd   -568(%rbp),%xmm0
        movsd   .LC4(%rip),%xmm2
        mulsd   -576(%rbp),%xmm2
        subsd   %xmm2,%xmm0
        movsd   .LC3(%rip),%xmm2
        mulsd   -584(%rbp),%xmm2
        addsd   %xmm2,%xmm0
        movsd   %xmm0,%xmm2
        mulsd   %xmm0,%xmm2
        mulsd   .LC025(%rip),%xmm2
        addsd   %xmm2,%xmm1
        movsd   %xmm1,-656(%rbp)

        movsd   -576(%rbp),%xmm0
        movsd   .LC2(%rip),%xmm1
        mulsd   -584(%rbp),%xmm1
        subsd   %xmm1,%xmm0
        addsd   -592(%rbp),%xmm0
        movsd   %xmm0,%xmm1
        mulsd   %xmm0,%xmm1
        mulsd   .LC1312(%rip),%xmm1
        movsd   -576(%rbp),%xmm0
        subsd   -592(%rbp),%xmm0
        movsd   %xmm0,%xmm2
        mulsd   %xmm0,%xmm2
        mulsd   .LC025(%rip),%xmm2
        addsd   %xmm2,%xmm1
        movsd   %xmm1,-664(%rbp)

        movsd   -584(%rbp),%xmm0
        movsd   .LC2(%rip),%xmm1
        mulsd   -592(%rbp),%xmm1
        subsd   %xmm1,%xmm0
        addsd   -600(%rbp),%xmm0
        movsd   %xmm0,%xmm1
        mulsd   %xmm0,%xmm1
        mulsd   .LC1312(%rip),%xmm1
        movsd   .LC3(%rip),%xmm0
        mulsd   -584(%rbp),%xmm0
        movsd   .LC4(%rip),%xmm2
        mulsd   -592(%rbp),%xmm2
        subsd   %xmm2,%xmm0
        addsd   -600(%rbp),%xmm0
        movsd   %xmm0,%xmm2
        mulsd   %xmm0,%xmm2
        mulsd   .LC025(%rip),%xmm2
        addsd   %xmm2,%xmm1
        movsd   %xmm1,-672(%rbp)

        movsd   -656(%rbp),%xmm0
        subsd   -672(%rbp),%xmm0
        andpd   .Labs(%rip),%xmm0
        movsd   %xmm0,-680(%rbp)

        movsd   -656(%rbp),%xmm0
        addsd   .LC1e36(%rip),%xmm0
        movsd   -680(%rbp),%xmm1
        divsd   %xmm0,%xmm1
        addsd   .LC1(%rip),%xmm1
        movsd   %xmm1,-656(%rbp)
        movsd   -664(%rbp),%xmm0
        addsd   .LC1e36(%rip),%xmm0
        movsd   -680(%rbp),%xmm1
        divsd   %xmm0,%xmm1
        addsd   .LC1(%rip),%xmm1
        movsd   %xmm1,-664(%rbp)
        movsd   -672(%rbp),%xmm0
        addsd   .LC1e36(%rip),%xmm0
        movsd   -680(%rbp),%xmm1
        divsd   %xmm0,%xmm1
        addsd   .LC1(%rip),%xmm1
        movsd   %xmm1,-672(%rbp)

        movsd   .LC01(%rip),%xmm0
        mulsd   -656(%rbp),%xmm0
        movsd   .LC06(%rip),%xmm1
        mulsd   -664(%rbp),%xmm1
        movsd   .LC03(%rip),%xmm2
        mulsd   -672(%rbp),%xmm2
        movsd   %xmm0,%xmm3
        addsd   %xmm1,%xmm3
        addsd   %xmm2,%xmm3
        movsd   %xmm0,%xmm4
        divsd   %xmm3,%xmm4
        mulsd   -608(%rbp),%xmm4
        movsd   %xmm1,%xmm5
        divsd   %xmm3,%xmm5
        mulsd   -616(%rbp),%xmm5
        addsd   %xmm5,%xmm4
        movsd   %xmm2,%xmm5
        divsd   %xmm3,%xmm5
        mulsd   -624(%rbp),%xmm5
        addsd   %xmm5,%xmm4
        movsd   %xmm4,-688(%rbp)

        movsd   .LC03(%rip),%xmm0
        mulsd   -656(%rbp),%xmm0
        movsd   .LC06(%rip),%xmm1
        mulsd   -664(%rbp),%xmm1
        movsd   .LC01(%rip),%xmm2
        mulsd   -672(%rbp),%xmm2
        movsd   %xmm0,%xmm3
        addsd   %xmm1,%xmm3
        addsd   %xmm2,%xmm3
        movsd   %xmm0,%xmm4
        divsd   %xmm3,%xmm4
        mulsd   -632(%rbp),%xmm4
        movsd   %xmm1,%xmm5
        divsd   %xmm3,%xmm5
        mulsd   -640(%rbp),%xmm5
        addsd   %xmm5,%xmm4
        movsd   %xmm2,%xmm5
        divsd   %xmm3,%xmm5
        mulsd   -648(%rbp),%xmm5
        addsd   %xmm5,%xmm4
        movsd   %xmm4,-696(%rbp)

        movsd   -704(%rbp),%xmm0
        movsd   .LC1(%rip),%xmm1
        subsd   %xmm0,%xmm1
        movsd   %xmm0,%xmm2
        mulsd   -696(%rbp),%xmm2
        movsd   %xmm1,%xmm3
        mulsd   -584(%rbp),%xmm3
        addsd   %xmm3,%xmm2
        movsd   %xmm2,-696(%rbp)
        movsd   %xmm0,%xmm2
        mulsd   -688(%rbp),%xmm2
        movsd   %xmm1,%xmm3
        mulsd   -584(%rbp),%xmm3
        addsd   %xmm3,%xmm2
        movsd   %xmm2,-688(%rbp)

        movsd   -688(%rbp),%xmm0
        subsd   -584(%rbp),%xmm0
        movsd   -584(%rbp),%xmm1
        subsd   -696(%rbp),%xmm1
        mulsd   %xmm1,%xmm0
        xorpd   %xmm2,%xmm2
        ucomisd %xmm2,%xmm0
        jp      .Lnoclamp
        ja      .Lnoclamp
        movsd   -584(%rbp),%xmm0
        movsd   %xmm0,-696(%rbp)
        movsd   %xmm0,-688(%rbp)
.Lnoclamp:
        movsd   -696(%rbp),%xmm0
        movsd   %xmm0,-224(%rbp,%rcx,8)   /* qm[v] = um */
        movsd   -688(%rbp),%xmm0
        movsd   %xmm0,-280(%rbp,%rcx,8)   /* qp[v] = up */

        incl    %ecx
        cmpl    $7,%ecx
        jl      .Lvloop

        movsd   -88(%rbp),%xmm1
        movsd   -224(%rbp),%xmm0
        ucomisd %xmm1,%xmm0
        jp      .Lqf1
        jae     .Lqf1
        movsd   %xmm1,-224(%rbp)
.Lqf1:
        movsd   -96(%rbp),%xmm1
        movsd   -192(%rbp),%xmm0
        ucomisd %xmm1,%xmm0
        jp      .Lqf2
        jae     .Lqf2
        movsd   %xmm1,-192(%rbp)
.Lqf2:
        movsd   -88(%rbp),%xmm1
        movsd   -280(%rbp),%xmm0
        ucomisd %xmm1,%xmm0
        jp      .Lqf3
        jae     .Lqf3
        movsd   %xmm1,-280(%rbp)
.Lqf3:
        movsd   -96(%rbp),%xmm1
        movsd   -248(%rbp),%xmm0
        ucomisd %xmm1,%xmm0
        jp      .Lqf4
        jae     .Lqf4
        movsd   %xmm1,-248(%rbp)
.Lqf4:

        /* ---------------- flux update for c >= 0 ---------------- */
        testq   %r12,%r12
        js      .Lskipflux

        imulq   $40,%r12,%r11
        addq    %rbx,%r11                /* F = flux + 5*c */

        xorl    %eax,%eax
        movq    -72(%rbp),%rdx
        testq   %rdx,%rdx
        je      .Lhll_done
        movq    (%r15,%r12,8),%rdx
        testq   %rdx,%rdx
        jne     .Lhll_one
        movq    8(%r15,%r12,8),%rdx
        testq   %rdx,%rdx
        je      .Lhll_done
.Lhll_one:
        movl    $1,%eax
.Lhll_done:
        movq    %rax,-728(%rbp)          /* hll */

        /* ------------- riemann(prevp, qm, hll, tiny, F) ------------- */
        movsd   -168(%rbp),%xmm0
        minsd   -224(%rbp),%xmm0
        minsd   -136(%rbp),%xmm0
        minsd   -192(%rbp),%xmm0
        ucomisd -80(%rbp),%xmm0
        jp      .Lr_ok
        jb      .Lr_zero
.Lr_ok:
        movsd   -128(%rbp),%xmm1
        mulsd   -136(%rbp),%xmm1
        divsd   -168(%rbp),%xmm1
        sqrtsd  %xmm1,%xmm1
        movsd   -184(%rbp),%xmm2
        mulsd   -192(%rbp),%xmm2
        divsd   -224(%rbp),%xmm2
        sqrtsd  %xmm2,%xmm2

        movsd   -160(%rbp),%xmm3
        subsd   %xmm1,%xmm3
        movsd   -216(%rbp),%xmm4
        subsd   %xmm2,%xmm4
        minsd   %xmm4,%xmm3
        movsd   %xmm3,-712(%rbp)         /* sl */

        movsd   -160(%rbp),%xmm3
        addsd   %xmm1,%xmm3
        movsd   -216(%rbp),%xmm4
        addsd   %xmm2,%xmm4
        maxsd   %xmm4,%xmm3
        movsd   %xmm3,-720(%rbp)         /* sr */

        CONS    -168(%rbp),-160(%rbp),-152(%rbp),-144(%rbp),-120(%rbp),-320(%rbp),-312(%rbp),-304(%rbp),-296(%rbp),-288(%rbp)
        CONS    -224(%rbp),-216(%rbp),-208(%rbp),-200(%rbp),-176(%rbp),-360(%rbp),-352(%rbp),-344(%rbp),-336(%rbp),-328(%rbp)
        PHYS    -160(%rbp),-136(%rbp),-320(%rbp),-312(%rbp),-304(%rbp),-296(%rbp),-288(%rbp),-400(%rbp),-392(%rbp),-384(%rbp),-376(%rbp),-368(%rbp)
        PHYS    -216(%rbp),-192(%rbp),-360(%rbp),-352(%rbp),-344(%rbp),-336(%rbp),-328(%rbp),-440(%rbp),-432(%rbp),-424(%rbp),-416(%rbp),-408(%rbp)

        cmpq    $0,-728(%rbp)
        jne     .Lhll_branch

        movsd   -712(%rbp),%xmm0
        ucomisd .LC0(%rip),%xmm0
        jp      .Lnonhll_sr
        jae     .Lcopy_fl
.Lnonhll_sr:
        movsd   -720(%rbp),%xmm0
        ucomisd .LC0(%rip),%xmm0
        jp      .Lstar
        jb      .Lcopy_fr
        jmp     .Lstar

.Lhll_branch:
        movsd   -712(%rbp),%xmm0
        ucomisd .LC0(%rip),%xmm0
        jp      .Lhll_sr
        ja      .Lcopy_fl
.Lhll_sr:
        movsd   -720(%rbp),%xmm0
        ucomisd .LC0(%rip),%xmm0
        jp      .Lhll_comb
        jb      .Lcopy_fr
.Lhll_comb:
        movsd   -720(%rbp),%xmm8
        movsd   -712(%rbp),%xmm9
        movsd   %xmm8,%xmm10
        subsd   %xmm9,%xmm10
        movsd   %xmm8,%xmm11
        mulsd   %xmm9,%xmm11
        xorl    %ecx,%ecx
.Lhll_v:
        movsd   -400(%rbp,%rcx,8),%xmm0
        mulsd   %xmm8,%xmm0
        movsd   -440(%rbp,%rcx,8),%xmm1
        mulsd   %xmm9,%xmm1
        subsd   %xmm1,%xmm0
        movsd   -360(%rbp,%rcx,8),%xmm2
        subsd   -320(%rbp,%rcx,8),%xmm2
        mulsd   %xmm11,%xmm2
        addsd   %xmm2,%xmm0
        divsd   %xmm10,%xmm0
        movsd   %xmm0,(%r11,%rcx,8)
        incl    %ecx
        cmpl    $5,%ecx
        jl      .Lhll_v
        jmp     .Lriem_done

        /* ------------- star region (exact path) ------------- */
.Lstar:
        movsd   -712(%rbp),%xmm0
        subsd   -160(%rbp),%xmm0
        mulsd   -168(%rbp),%xmm0
        movsd   %xmm0,-752(%rbp)         /* lm */
        movsd   -720(%rbp),%xmm0
        subsd   -216(%rbp),%xmm0
        mulsd   -224(%rbp),%xmm0
        movsd   %xmm0,-760(%rbp)         /* rm */
        movsd   -760(%rbp),%xmm1
        mulsd   -216(%rbp),%xmm1
        movsd   -752(%rbp),%xmm2
        mulsd   -160(%rbp),%xmm2
        subsd   %xmm2,%xmm1
        addsd   -136(%rbp),%xmm1
        subsd   -192(%rbp),%xmm1
        movsd   -760(%rbp),%xmm2
        subsd   -752(%rbp),%xmm2
        divsd   %xmm2,%xmm1
        movsd   %xmm1,-736(%rbp)         /* contact */
        movsd   %xmm1,%xmm2
        subsd   -160(%rbp),%xmm2
        mulsd   -752(%rbp),%xmm2
        addsd   -136(%rbp),%xmm2
        movsd   %xmm2,-744(%rbp)         /* pstar */

        ucomisd .LC0(%rip),%xmm1
        jp      .LstarR
        jb      .LstarR

.LstarL:
        movsd   -712(%rbp),%xmm0
        subsd   -160(%rbp),%xmm0
        movsd   %xmm0,-768(%rbp)         /* numer */
        movsd   -712(%rbp),%xmm1
        subsd   -736(%rbp),%xmm1
        movsd   %xmm1,-776(%rbp)         /* denom */
        movsd   -168(%rbp),%xmm2
        mulsd   -768(%rbp),%xmm2
        divsd   -776(%rbp),%xmm2
        movsd   %xmm2,-480(%rbp)         /* us[0] */
        movsd   -304(%rbp),%xmm3
        mulsd   -768(%rbp),%xmm3
        divsd   -776(%rbp),%xmm3
        movsd   %xmm3,-464(%rbp)         /* us[2] */
        movsd   -296(%rbp),%xmm3
        mulsd   -768(%rbp),%xmm3
        divsd   -776(%rbp),%xmm3
        movsd   %xmm3,-456(%rbp)         /* us[3] */
        movsd   %xmm2,%xmm3
        mulsd   -736(%rbp),%xmm3
        movsd   %xmm3,-472(%rbp)         /* us[1] */
        movsd   -288(%rbp),%xmm4
        mulsd   -768(%rbp),%xmm4
        movsd   -744(%rbp),%xmm5
        mulsd   -736(%rbp),%xmm5
        addsd   %xmm5,%xmm4
        movsd   -136(%rbp),%xmm5
        mulsd   -160(%rbp),%xmm5
        subsd   %xmm5,%xmm4
        divsd   -776(%rbp),%xmm4
        movsd   %xmm4,-448(%rbp)         /* us[4] */
        movsd   -712(%rbp),%xmm8
        xorl    %ecx,%ecx
.LstarL_v:
        movsd   -480(%rbp,%rcx,8),%xmm0
        subsd   -320(%rbp,%rcx,8),%xmm0
        mulsd   %xmm8,%xmm0
        addsd   -400(%rbp,%rcx,8),%xmm0
        movsd   %xmm0,(%r11,%rcx,8)
        incl    %ecx
        cmpl    $5,%ecx
        jl      .LstarL_v
        jmp     .Lriem_done

.LstarR:
        movsd   -720(%rbp),%xmm0
        subsd   -216(%rbp),%xmm0
        movsd   %xmm0,-768(%rbp)
        movsd   -720(%rbp),%xmm1
        subsd   -736(%rbp),%xmm1
        movsd   %xmm1,-776(%rbp)
        movsd   -224(%rbp),%xmm2
        mulsd   -768(%rbp),%xmm2
        divsd   -776(%rbp),%xmm2
        movsd   %xmm2,-480(%rbp)
        movsd   -344(%rbp),%xmm3
        mulsd   -768(%rbp),%xmm3
        divsd   -776(%rbp),%xmm3
        movsd   %xmm3,-464(%rbp)
        movsd   -336(%rbp),%xmm3
        mulsd   -768(%rbp),%xmm3
        divsd   -776(%rbp),%xmm3
        movsd   %xmm3,-456(%rbp)
        movsd   %xmm2,%xmm3
        mulsd   -736(%rbp),%xmm3
        movsd   %xmm3,-472(%rbp)
        movsd   -328(%rbp),%xmm4
        mulsd   -768(%rbp),%xmm4
        movsd   -744(%rbp),%xmm5
        mulsd   -736(%rbp),%xmm5
        addsd   %xmm5,%xmm4
        movsd   -192(%rbp),%xmm5
        mulsd   -216(%rbp),%xmm5
        subsd   %xmm5,%xmm4
        divsd   -776(%rbp),%xmm4
        movsd   %xmm4,-448(%rbp)
        movsd   -720(%rbp),%xmm8
        xorl    %ecx,%ecx
.LstarR_v:
        movsd   -480(%rbp,%rcx,8),%xmm0
        subsd   -360(%rbp,%rcx,8),%xmm0
        mulsd   %xmm8,%xmm0
        addsd   -440(%rbp,%rcx,8),%xmm0
        movsd   %xmm0,(%r11,%rcx,8)
        incl    %ecx
        cmpl    $5,%ecx
        jl      .LstarR_v
        jmp     .Lriem_done

        /* F = fl */
.Lcopy_fl:
        movsd   -400(%rbp),%xmm0
        movsd   %xmm0,(%r11)
        movsd   -392(%rbp),%xmm0
        movsd   %xmm0,8(%r11)
        movsd   -384(%rbp),%xmm0
        movsd   %xmm0,16(%r11)
        movsd   -376(%rbp),%xmm0
        movsd   %xmm0,24(%r11)
        movsd   -368(%rbp),%xmm0
        movsd   %xmm0,32(%r11)
        jmp     .Lriem_done

        /* F = fr */
.Lcopy_fr:
        movsd   -440(%rbp),%xmm0
        movsd   %xmm0,(%r11)
        movsd   -432(%rbp),%xmm0
        movsd   %xmm0,8(%r11)
        movsd   -424(%rbp),%xmm0
        movsd   %xmm0,16(%r11)
        movsd   -416(%rbp),%xmm0
        movsd   %xmm0,24(%r11)
        movsd   -408(%rbp),%xmm0
        movsd   %xmm0,32(%r11)
        jmp     .Lriem_done

        /* F = 0 */
.Lr_zero:
        xorpd   %xmm0,%xmm0
        movsd   %xmm0,(%r11)
        movsd   %xmm0,8(%r11)
        movsd   %xmm0,16(%r11)
        movsd   %xmm0,24(%r11)
        movsd   %xmm0,32(%r11)

.Lriem_done:
        /* ---------------- artificial viscosity ---------------- */
        xorpd   %xmm1,%xmm1
        movsd   -104(%rbp),%xmm0
        ucomisd %xmm1,%xmm0
        jp      .Lvisc
        je      .Lskipvisc
.Lvisc:
        movsd   -48(%r10),%xmm0
        subsd   8(%r10),%xmm0
        ucomisd %xmm1,%xmm0
        jp      .Lcvz
        jbe     .Lcvz
        movsd   %xmm0,%xmm2
        jmp     .Lcvo
.Lcvz:
        xorpd   %xmm2,%xmm2
.Lcvo:
        mulsd   -104(%rbp),%xmm2
        movsd   %xmm2,-784(%rbp)         /* nu */

        CONS    -56(%r10),-48(%r10),-40(%r10),-32(%r10),-8(%r10),-520(%rbp),-512(%rbp),-504(%rbp),-496(%rbp),-488(%rbp)
        CONS    0(%r10),8(%r10),16(%r10),24(%r10),48(%r10),-560(%rbp),-552(%rbp),-544(%rbp),-536(%rbp),-528(%rbp)

        /* F[v] += nu * (ua[v] - ub[v]) */
        movsd   -520(%rbp),%xmm0
        subsd   -560(%rbp),%xmm0
        mulsd   -784(%rbp),%xmm0
        movsd   (%r11),%xmm1
        addsd   %xmm0,%xmm1
        movsd   %xmm1,(%r11)
        movsd   -512(%rbp),%xmm0
        subsd   -552(%rbp),%xmm0
        mulsd   -784(%rbp),%xmm0
        movsd   8(%r11),%xmm1
        addsd   %xmm0,%xmm1
        movsd   %xmm1,8(%r11)
        movsd   -504(%rbp),%xmm0
        subsd   -544(%rbp),%xmm0
        mulsd   -784(%rbp),%xmm0
        movsd   16(%r11),%xmm1
        addsd   %xmm0,%xmm1
        movsd   %xmm1,16(%r11)
        movsd   -496(%rbp),%xmm0
        subsd   -536(%rbp),%xmm0
        mulsd   -784(%rbp),%xmm0
        movsd   24(%r11),%xmm1
        addsd   %xmm0,%xmm1
        movsd   %xmm1,24(%r11)
        movsd   -488(%rbp),%xmm0
        subsd   -528(%rbp),%xmm0
        mulsd   -784(%rbp),%xmm0
        movsd   32(%r11),%xmm1
        addsd   %xmm0,%xmm1
        movsd   %xmm1,32(%r11)
.Lskipvisc:
.Lskipflux:
        /* ---------------- prevp = qp ---------------- */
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
        addq    $808,%rsp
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
.LC1312: .quad   0x3ff1555555555555
.LC1e36: .double 1e-36
.LC1e99: .double 1e-99
.LC01:   .double 0.1
.LC03:   .double 0.3
.LC06:   .double 0.6
.LC075:  .double 0.75
.LC085:  .double 0.85

        .section .note.GNU-stack,"",@progbits
