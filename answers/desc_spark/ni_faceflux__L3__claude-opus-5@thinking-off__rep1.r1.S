/* ni_faceflux: x86-64 System V, AT&T syntax, SSE2 scalar
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres,
 *                  double cvisc, double *flux)
 *
 * rdi=n, rsi=q, rdx=shock, rcx=hybrid
 * xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc
 * 16(%rbp)=flux
 *
 * Strategy: no variable-size stack allocation (avoids stack overflow /
 * frame-overlap bugs).  We loop over faces f = 0..n.  For each face we need
 *   left  state = right-face reconstruction of cell f-1
 *   right state = left-face  reconstruction of cell f
 * We keep two 14-double reconstruction buffers (recA, recB) and roll them:
 * at the top of iteration f, "prev" holds the reconstruction of cell f-1
 * (computed during iteration f-1, or computed specially before the loop for
 * f = 0), and we compute "cur" = reconstruction of cell f.
 *
 * A reconstruction buffer holds 14 doubles:
 *   [0..6]  right-face state (rho,u,v,w,p,gamma,eint)
 *   [7..13] left-face  state
 */

	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function

/* ------------------------- constants ------------------------- */
	.section	.rodata
	.align	8
.LC_one:	.double 1.0
.LC_half:	.double 0.5
.LC_1e99:	.double 1.0e-99
.LC_1e36:	.double 1.0e-36
.LC_0p85:	.double 0.85
.LC_0p10:	.double 0.10
.LC_0p75:	.double 0.75
.LC_0p50:	.double 0.50
.LC_13o12:	.double 1.0833333333333333333333333333
.LC_0p25:	.double 0.25
.LC_sixth:	.double 0.166666666666666666666666666667
.LC_p1:		.double 0.1
.LC_p6:		.double 0.6
.LC_p3:		.double 0.3
.LC_two:	.double 2.0
.LC_three:	.double 3.0
.LC_four:	.double 4.0
.LC_five:	.double 5.0
.LC_seven:	.double 7.0
.LC_eleven:	.double 11.0
	.align	16
.LC_absmask:	.quad 0x7fffffffffffffff
		.quad 0x7fffffffffffffff

	.text

/* ===================== frame layout (rel. %rbp) =====================
 *   -8   flux ptr
 *  -16   q ptr
 *  -24   shock ptr
 *  -32   n
 *  -40   hybrid
 *  -48   tiny
 *  -56   smalldens
 *  -64   smallpres
 *  -72   cvisc
 *  -80   face index f
 *  -88   ptr to "prev" recon buffer  (cell f-1)
 *  -96   ptr to "cur"  recon buffer  (cell f)
 * -104   saved cell index for recon routine
 * -112   recon: flattening coefficient
 * -120   recon: scratch d
 * -128   recon: scratch b
 * -136   recon: scratch z
 * -144   recon: b1
 * -152   recon: b2
 * -160   recon: b3
 * -168   recon: tau
 * -176   recon: c1
 * -184   recon: c2
 * -192   recon: c3
 * -200   recon: poly1
 * -208   recon: poly2
 * -216   recon: poly3
 * -224   recon: right value
 * -232   recon: left value
 * -240   recon return address
 * -248   (pad)
 *
 *  recon buffer A: -368 .. -256   (14 doubles = 112 bytes) base -368
 *  recon buffer B: -480 .. -369   base -480
 *
 *  consL (5 doubles)  base -520
 *  consR (5 doubles)  base -560
 *  fphysL(5 doubles)  base -600
 *  fphysR(5 doubles)  base -640
 *  SL  -648
 *  SR  -656
 *  cL  -664 ; uL -672 ; rhoL -680 ; pL -688 ; EL -696
 *  cR  -704 ; uR -712 ; rhoR -720 ; pR -728 ; ER -736
 *  mL  -744 ; mR -752 ; qs -760 ; ps -768
 *  star0..star4 : -776 -784 -792 -800 -808
 *  (pad to -832)
 * ==================================================================== */

#define FRAMESZ 896

ni_faceflux:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$FRAMESZ, %rsp
	andq	$-16, %rsp

	movq	%rdi, -32(%rbp)		/* n */
	movq	%rsi, -16(%rbp)		/* q */
	movq	%rdx, -24(%rbp)		/* shock */
	movq	%rcx, -40(%rbp)		/* hybrid */
	movsd	%xmm0, -48(%rbp)	/* tiny */
	movsd	%xmm1, -56(%rbp)	/* smalldens */
	movsd	%xmm2, -64(%rbp)	/* smallpres */
	movsd	%xmm3, -72(%rbp)	/* cvisc */
	movq	16(%rbp), %rax
	movq	%rax, -8(%rbp)		/* flux */

	/* prev = bufA, cur = bufB */
	leaq	-368(%rbp), %rax
	movq	%rax, -88(%rbp)
	leaq	-480(%rbp), %rax
	movq	%rax, -96(%rbp)

	/* ---- pre-loop: reconstruct cell -1 into "prev" ---- */
	movq	$-1, -104(%rbp)
	movq	-88(%rbp), %r12
	call	.Lrecon

	movq	$0, -80(%rbp)

/* ==================================================================
 *                        face loop  f = 0 .. n
 * ================================================================== */
.Lface_loop:
	movq	-80(%rbp), %rax
	cmpq	-32(%rbp), %rax
	jg	.Lface_done

	/* reconstruct cell f into "cur" */
	movq	%rax, -104(%rbp)
	movq	-96(%rbp), %r12
	call	.Lrecon

	/* left state  = prev[0..6]  (right-face of cell f-1) */
	movq	-88(%rbp), %r14
	/* right state = cur[7..13]  (left-face of cell f) */
	movq	-96(%rbp), %r15
	addq	$56, %r15

	/* output pointer flux + 40*f */
	movq	-80(%rbp), %rax
	imulq	$40, %rax, %rax
	addq	-8(%rbp), %rax
	movq	%rax, %rbx

	/* ---- tiny test ---- */
	movsd	0(%r14), %xmm0
	movsd	0(%r15), %xmm1
	minsd	%xmm1, %xmm0
	movsd	32(%r14), %xmm1
	minsd	%xmm1, %xmm0
	movsd	32(%r15), %xmm1
	minsd	%xmm1, %xmm0
	movsd	-48(%rbp), %xmm1
	comisd	%xmm1, %xmm0
	jae	.Lriemann

	xorpd	%xmm0, %xmm0
	movsd	%xmm0, 0(%rbx)
	movsd	%xmm0, 8(%rbx)
	movsd	%xmm0, 16(%rbx)
	movsd	%xmm0, 24(%rbx)
	movsd	%xmm0, 32(%rbx)
	jmp	.Lviscosity

.Lriemann:
	/* ============ left side: conserved, physical flux, c, etc. ====== */
	movsd	0(%r14), %xmm0		/* rho */
	movsd	8(%r14), %xmm1		/* u */
	movsd	16(%r14), %xmm2		/* v */
	movsd	24(%r14), %xmm3		/* w */
	movsd	32(%r14), %xmm4		/* p */
	movsd	48(%r14), %xmm5		/* eint */

	movsd	%xmm0, -520(%rbp)
	movapd	%xmm0, %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, -512(%rbp)
	movapd	%xmm0, %xmm7
	mulsd	%xmm2, %xmm7
	movsd	%xmm7, -504(%rbp)
	movapd	%xmm0, %xmm8
	mulsd	%xmm3, %xmm8
	movsd	%xmm8, -496(%rbp)
	/* E = 0.5 rho (u^2+v^2+w^2) + eint */
	movapd	%xmm1, %xmm9
	mulsd	%xmm9, %xmm9
	movapd	%xmm2, %xmm10
	mulsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm9
	movapd	%xmm3, %xmm10
	mulsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm9
	mulsd	%xmm0, %xmm9
	mulsd	.LC_half(%rip), %xmm9
	addsd	%xmm5, %xmm9
	movsd	%xmm9, -488(%rbp)	/* consL[4] */

	/* physical flux L at -600 */
	movsd	-520(%rbp), %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, -600(%rbp)
	movsd	-512(%rbp), %xmm10
	mulsd	%xmm1, %xmm10
	addsd	%xmm4, %xmm10
	movsd	%xmm10, -592(%rbp)
	movsd	-504(%rbp), %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, -584(%rbp)
	movsd	-496(%rbp), %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, -576(%rbp)
	movapd	%xmm9, %xmm10
	addsd	%xmm4, %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, -568(%rbp)

	/* cL */
	movsd	40(%r14), %xmm11
	mulsd	%xmm4, %xmm11
	divsd	%xmm0, %xmm11
	sqrtsd	%xmm11, %xmm11
	movsd	%xmm11, -664(%rbp)
	movsd	%xmm1, -672(%rbp)
	movsd	%xmm0, -680(%rbp)
	movsd	%xmm4, -688(%rbp)
	movsd	%xmm9, -696(%rbp)

	/* ============ right side ====== */
	movsd	0(%r15), %xmm0
	movsd	8(%r15), %xmm1
	movsd	16(%r15), %xmm2
	movsd	24(%r15), %xmm3
	movsd	32(%r15), %xmm4
	movsd	48(%r15), %xmm5

	movsd	%xmm0, -560(%rbp)
	movapd	%xmm0, %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, -552(%rbp)
	movapd	%xmm0, %xmm7
	mulsd	%xmm2, %xmm7
	movsd	%xmm7, -544(%rbp)
	movapd	%xmm0, %xmm8
	mulsd	%xmm3, %xmm8
	movsd	%xmm8, -536(%rbp)
	movapd	%xmm1, %xmm9
	mulsd	%xmm9, %xmm9
	movapd	%xmm2, %xmm10
	mulsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm9
	movapd	%xmm3, %xmm10
	mulsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm9
	mulsd	%xmm0, %xmm9
	mulsd	.LC_half(%rip), %xmm9
	addsd	%xmm5, %xmm9
	movsd	%xmm9, -528(%rbp)	/* consR[4] */

	movsd	-560(%rbp), %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, -640(%rbp)
	movsd	-552(%rbp), %xmm10
	mulsd	%xmm1, %xmm10
	addsd	%xmm4, %xmm10
	movsd	%xmm10, -632(%rbp)
	movsd	-544(%rbp), %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, -624(%rbp)
	movsd	-536(%rbp), %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, -616(%rbp)
	movapd	%xmm9, %xmm10
	addsd	%xmm4, %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, -608(%rbp)

	movsd	40(%r15), %xmm11
	mulsd	%xmm4, %xmm11
	divsd	%xmm0, %xmm11
	sqrtsd	%xmm11, %xmm11
	movsd	%xmm11, -704(%rbp)
	movsd	%xmm1, -712(%rbp)
	movsd	%xmm0, -720(%rbp)
	movsd	%xmm4, -728(%rbp)
	movsd	%xmm9, -736(%rbp)

	/* ---- Davis wave speeds ---- */
	movsd	-672(%rbp), %xmm0
	subsd	-664(%rbp), %xmm0
	movsd	-712(%rbp), %xmm1
	subsd	-704(%rbp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, -648(%rbp)	/* SL */

	movsd	-672(%rbp), %xmm0
	addsd	-664(%rbp), %xmm0
	movsd	-712(%rbp), %xmm1
	addsd	-704(%rbp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, -656(%rbp)	/* SR */

	/* ---- branch select ---- */
	cmpq	$0, -40(%rbp)
	je	.Lhllc_path
	movq	-24(%rbp), %rax
	movq	-80(%rbp), %rcx		/* f */
	movq	(%rax,%rcx,8), %r8	/* shock[f]   == cell f-1 */
	movq	8(%rax,%rcx,8), %r9	/* shock[f+1] == cell f   */
	orq	%r9, %r8
	jnz	.Lhll_path

/* ---------------------------- HLLC --------------------------- */
.Lhllc_path:
	movsd	-648(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0		/* SL vs 0 */
	jb	.Lhllc_not_left
	leaq	-600(%rbp), %rsi
	jmp	.Lcopy_flux
.Lhllc_not_left:
	movsd	-656(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0		/* SR vs 0 */
	jae	.Lhllc_star
	leaq	-640(%rbp), %rsi
	jmp	.Lcopy_flux

.Lhllc_star:
	/* mL = rhoL (SL - uL), mR = rhoR (SR - uR) */
	movsd	-648(%rbp), %xmm0
	subsd	-672(%rbp), %xmm0
	mulsd	-680(%rbp), %xmm0
	movsd	%xmm0, -744(%rbp)
	movsd	-656(%rbp), %xmm1
	subsd	-712(%rbp), %xmm1
	mulsd	-720(%rbp), %xmm1
	movsd	%xmm1, -752(%rbp)

	/* qs = (mR uR - mL uL + pL - pR)/(mR - mL) */
	movapd	%xmm1, %xmm2
	mulsd	-712(%rbp), %xmm2
	movapd	%xmm0, %xmm3
	mulsd	-672(%rbp), %xmm3
	subsd	%xmm3, %xmm2
	addsd	-688(%rbp), %xmm2
	subsd	-728(%rbp), %xmm2
	movapd	%xmm1, %xmm4
	subsd	%xmm0, %xmm4
	divsd	%xmm4, %xmm2
	movsd	%xmm2, -760(%rbp)	/* qs */

	/* ps = mL (qs - uL) + pL */
	movapd	%xmm2, %xmm5
	subsd	-672(%rbp), %xmm5
	mulsd	%xmm0, %xmm5
	addsd	-688(%rbp), %xmm5
	movsd	%xmm5, -768(%rbp)	/* ps */

	/* pick side */
	xorpd	%xmm6, %xmm6
	comisd	%xmm6, %xmm2		/* qs vs 0 */
	jb	.Lhllc_right_side

	movsd	-648(%rbp), %xmm7	/* S  = SL */
	movq	%r14, %r13		/* state ptr */
	leaq	-520(%rbp), %r12	/* cons */
	leaq	-600(%rbp), %r9		/* phys flux */
	movsd	-672(%rbp), %xmm8	/* u   */
	movsd	-680(%rbp), %xmm9	/* rho */
	movsd	-688(%rbp), %xmm10	/* p   */
	movsd	-696(%rbp), %xmm11	/* E   */
	jmp	.Lhllc_assemble
.Lhllc_right_side:
	movsd	-656(%rbp), %xmm7
	movq	%r15, %r13
	leaq	-560(%rbp), %r12
	leaq	-640(%rbp), %r9
	movsd	-712(%rbp), %xmm8
	movsd	-720(%rbp), %xmm9
	movsd	-728(%rbp), %xmm10
	movsd	-736(%rbp), %xmm11

.Lhllc_assemble:
	/* k = S - u ; d = S - qs ; r = k/d */
	movapd	%xmm7, %xmm0
	subsd	%xmm8, %xmm0		/* k */
	movapd	%xmm7, %xmm1
	subsd	-760(%rbp), %xmm1	/* d */
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2		/* r */

	movapd	%xmm9, %xmm3
	mulsd	%xmm2, %xmm3		/* rho*r */
	movsd	%xmm3, -776(%rbp)
	movapd	%xmm3, %xmm4
	mulsd	-760(%rbp), %xmm4
	movsd	%xmm4, -784(%rbp)
	movsd	16(%r13), %xmm4
	mulsd	%xmm3, %xmm4		/* (rho*r)*v */
	movsd	%xmm4, -792(%rbp)
	movsd	24(%r13), %xmm4
	mulsd	%xmm3, %xmm4
	movsd	%xmm4, -800(%rbp)
	/* star4 = (E k + ps qs - p u)/d */
	movapd	%xmm11, %xmm4
	mulsd	%xmm0, %xmm4
	movsd	-768(%rbp), %xmm5
	mulsd	-760(%rbp), %xmm5
	addsd	%xmm5, %xmm4
	movapd	%xmm10, %xmm5
	mulsd	%xmm8, %xmm5
	subsd	%xmm5, %xmm4
	divsd	%xmm1, %xmm4
	movsd	%xmm4, -808(%rbp)

	/* flux = phys + S*(star - cons) */
	movsd	-776(%rbp), %xmm0
	subsd	0(%r12), %xmm0
	mulsd	%xmm7, %xmm0
	addsd	0(%r9), %xmm0
	movsd	%xmm0, 0(%rbx)

	movsd	-784(%rbp), %xmm0
	subsd	8(%r12), %xmm0
	mulsd	%xmm7, %xmm0
	addsd	8(%r9), %xmm0
	movsd	%xmm0, 8(%rbx)

	movsd	-792(%rbp), %xmm0
	subsd	16(%r12), %xmm0
	mulsd	%xmm7, %xmm0
	addsd	16(%r9), %xmm0
	movsd	%xmm0, 16(%rbx)

	movsd	-800(%rbp), %xmm0
	subsd	24(%r12), %xmm0
	mulsd	%xmm7, %xmm0
	addsd	24(%r9), %xmm0
	movsd	%xmm0, 24(%rbx)

	movsd	-808(%rbp), %xmm0
	subsd	32(%r12), %xmm0
	mulsd	%xmm7, %xmm0
	addsd	32(%r9), %xmm0
	movsd	%xmm0, 32(%rbx)
	jmp	.Lviscosity

/* ----------------------------- HLL --------------------------- */
.Lhll_path:
	movsd	-648(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0		/* SL vs 0 */
	jbe	.Lhll_not_left
	leaq	-600(%rbp), %rsi
	jmp	.Lcopy_flux
.Lhll_not_left:
	movsd	-656(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0		/* SR vs 0 */
	jae	.Lhll_mid
	leaq	-640(%rbp), %rsi
	jmp	.Lcopy_flux
.Lhll_mid:
	movsd	-656(%rbp), %xmm6	/* SR */
	movsd	-648(%rbp), %xmm7	/* SL */
	movapd	%xmm6, %xmm8
	mulsd	%xmm7, %xmm8		/* SR*SL */
	movapd	%xmm6, %xmm9
	subsd	%xmm7, %xmm9		/* SR-SL */
	xorq	%rax, %rax
.Lhll_mid_loop:
	movsd	-600(%rbp,%rax), %xmm0	/* FL */
	mulsd	%xmm6, %xmm0
	movsd	-640(%rbp,%rax), %xmm1	/* FR */
	mulsd	%xmm7, %xmm1
	subsd	%xmm1, %xmm0
	movsd	-560(%rbp,%rax), %xmm2	/* UR */
	subsd	-520(%rbp,%rax), %xmm2	/* -UL */
	mulsd	%xmm8, %xmm2
	addsd	%xmm2, %xmm0
	divsd	%xmm9, %xmm0
	movsd	%xmm0, (%rbx,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jl	.Lhll_mid_loop
	jmp	.Lviscosity

.Lcopy_flux:
	movsd	0(%rsi), %xmm0
	movsd	%xmm0, 0(%rbx)
	movsd	8(%rsi), %xmm0
	movsd	%xmm0, 8(%rbx)
	movsd	16(%rsi), %xmm0
	movsd	%xmm0, 16(%rbx)
	movsd	24(%rsi), %xmm0
	movsd	%xmm0, 24(%rbx)
	movsd	32(%rsi), %xmm0
	movsd	%xmm0, 32(%rbx)

/* ------------------ step 4: artificial viscosity -------------- */
.Lviscosity:
	movsd	-72(%rbp), %xmm15	/* cvisc */
	xorpd	%xmm14, %xmm14
	ucomisd	%xmm14, %xmm15
	jp	.Lvisc_do
	je	.Lface_next
.Lvisc_do:
	/* cell A = f-1 -> q + 56*(f+2) ; cell B = f -> +56 */
	movq	-80(%rbp), %rax
	addq	$2, %rax
	imulq	$56, %rax, %rcx
	addq	-16(%rbp), %rcx
	movq	%rcx, %r12
	leaq	56(%rcx), %r13

	movsd	8(%r12), %xmm0
	subsd	8(%r13), %xmm0
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0
	mulsd	%xmm15, %xmm0
	movapd	%xmm0, %xmm13		/* nu */

	movsd	0(%r12), %xmm1
	movsd	8(%r12), %xmm2
	movsd	16(%r12), %xmm3
	movsd	24(%r12), %xmm4
	movsd	48(%r12), %xmm5
	movsd	0(%r13), %xmm6
	movsd	8(%r13), %xmm7
	movsd	16(%r13), %xmm8
	movsd	24(%r13), %xmm9
	movsd	48(%r13), %xmm10

	/* mass */
	movapd	%xmm1, %xmm11
	subsd	%xmm6, %xmm11
	mulsd	%xmm13, %xmm11
	addsd	0(%rbx), %xmm11
	movsd	%xmm11, 0(%rbx)
	/* x-mom */
	movapd	%xmm1, %xmm11
	mulsd	%xmm2, %xmm11
	movapd	%xmm6, %xmm12
	mulsd	%xmm7, %xmm12
	subsd	%xmm12, %xmm11
	mulsd	%xmm13, %xmm11
	addsd	8(%rbx), %xmm11
	movsd	%xmm11, 8(%rbx)
	/* y-mom */
	movapd	%xmm1, %xmm11
	mulsd	%xmm3, %xmm11
	movapd	%xmm6, %xmm12
	mulsd	%xmm8, %xmm12
	subsd	%xmm12, %xmm11
	mulsd	%xmm13, %xmm11
	addsd	16(%rbx), %xmm11
	movsd	%xmm11, 16(%rbx)
	/* z-mom */
	movapd	%xmm1, %xmm11
	mulsd	%xmm4, %xmm11
	movapd	%xmm6, %xmm12
	mulsd	%xmm9, %xmm12
	subsd	%xmm12, %xmm11
	mulsd	%xmm13, %xmm11
	addsd	24(%rbx), %xmm11
	movsd	%xmm11, 24(%rbx)
	/* energy */
	movapd	%xmm2, %xmm11
	mulsd	%xmm11, %xmm11
	movapd	%xmm3, %xmm12
	mulsd	%xmm12, %xmm12
	addsd	%xmm12, %xmm11
	movapd	%xmm4, %xmm12
	mulsd	%xmm12, %xmm12
	addsd	%xmm12, %xmm11
	mulsd	%xmm1, %xmm11
	mulsd	.LC_half(%rip), %xmm11
	addsd	%xmm5, %xmm11		/* EA */

	movapd	%xmm7, %xmm12
	mulsd	%xmm12, %xmm12
	movapd	%xmm8, %xmm0
	mulsd	%xmm0, %xmm0
	addsd	%xmm0, %xmm12
	movapd	%xmm9, %xmm0
	mulsd	%xmm0, %xmm0
	addsd	%xmm0, %xmm12
	mulsd	%xmm6, %xmm12
	mulsd	.LC_half(%rip), %xmm12
	addsd	%xmm10, %xmm12		/* EB */

	subsd	%xmm12, %xmm11
	mulsd	%xmm13, %xmm11
	addsd	32(%rbx), %xmm11
	movsd	%xmm11, 32(%rbx)

.Lface_next:
	/* roll buffers: prev <-> cur */
	movq	-88(%rbp), %rax
	movq	-96(%rbp), %rcx
	movq	%rcx, -88(%rbp)
	movq	%rax, -96(%rbp)

	incq	-80(%rbp)
	jmp	.Lface_loop
.Lface_done:

	leaq	-40(%rbp), %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

/* ==================================================================
 * .Lrecon : reconstruct cell c = -104(%rbp) into buffer at %r12
 *           (14 doubles: [0..6] right-face, [7..13] left-face)
 *           clobbers rax,rcx,r8,r9,r10,r11,r13,r14, xmm0-xmm12
 *           preserves r12, rbx, r15
 * Called with `call` ; uses the ordinary stack return address.
 * ================================================================== */
.Lrecon:
	/* %r14 = &q[cell c] = q + 56*(c+3) */
	movq	-104(%rbp), %rax
	addq	$3, %rax
	imulq	$56, %rax, %rax
	addq	-16(%rbp), %rax
	movq	%rax, %r13		/* r13 = base of cell c */

	/* ---------------- step 1: flattening ---------------- */
	/* d = |p(c+1) - p(c-1)| */
	movsd	88(%r13), %xmm0		/* 56+32 */
	subsd	-24(%r13), %xmm0	/* -56+32 */
	andpd	.LC_absmask(%rip), %xmm0
	movsd	%xmm0, -120(%rbp)	/* d */

	/* den = max(|p(c+2)-p(c-2)|, 1e-99) */
	movsd	144(%r13), %xmm1	/* 112+32 */
	subsd	-80(%r13), %xmm1	/* -112+32 */
	andpd	.LC_absmask(%rip), %xmm1
	movsd	.LC_1e99(%rip), %xmm2
	maxsd	%xmm2, %xmm1
	movapd	%xmm0, %xmm3
	divsd	%xmm1, %xmm3
	movsd	%xmm3, -128(%rbp)	/* b */

	/* z = d / (gamma(c)*p(c)) */
	movsd	40(%r13), %xmm4
	mulsd	32(%r13), %xmm4
	movapd	%xmm0, %xmm5
	divsd	%xmm4, %xmm5
	movsd	%xmm5, -136(%rbp)	/* z */

	movsd	.LC_one(%rip), %xmm7	/* default coeff = 1 */
	movsd	64(%r13), %xmm0		/* u(c+1) = 56+8 */
	movsd	8(%r13), %xmm1		/* u(c) */
	comisd	%xmm1, %xmm0
	jnb	.Lflat_done

	/* t1 = clamp((0.85-b)/0.10, 0, 1) */
	movsd	.LC_0p85(%rip), %xmm0
	subsd	-128(%rbp), %xmm0
	divsd	.LC_0p10(%rip), %xmm0
	xorpd	%xmm2, %xmm2
	maxsd	%xmm2, %xmm0
	movsd	.LC_one(%rip), %xmm3
	minsd	%xmm3, %xmm0
	/* t2 = min((0.75-z)/0.50, 1) */
	movsd	.LC_0p75(%rip), %xmm1
	subsd	-136(%rbp), %xmm1
	divsd	.LC_0p50(%rip), %xmm1
	minsd	%xmm3, %xmm1
	/* coeff = min(max(t1,t2),1) */
	maxsd	%xmm1, %xmm0
	minsd	%xmm3, %xmm0
	movapd	%xmm0, %xmm7
.Lflat_done:
	movsd	%xmm7, -112(%rbp)

	/* ---------------- step 2: per-variable WENO ---------------- */
	xorq	%r10, %r10		/* v = 0..6 */
.Lvar_loop:
	movq	%r10, %rax
	shlq	$3, %rax
	leaq	(%r13,%rax), %r14	/* &q[c][v] */

	movsd	-112(%r14), %xmm8	/* s0 */
	movsd	-56(%r14), %xmm9	/* s1 */
	movsd	0(%r14), %xmm10		/* s2 */
	movsd	56(%r14), %xmm11	/* s3 */
	movsd	112(%r14), %xmm12	/* s4 */

	/* b1 */
	movapd	%xmm8, %xmm0
	movapd	%xmm9, %xmm1
	addsd	%xmm1, %xmm1
	subsd	%xmm1, %xmm0
	addsd	%xmm10, %xmm0
	mulsd	%xmm0, %xmm0
	mulsd	.LC_13o12(%rip), %xmm0
	movapd	%xmm8, %xmm1
	movapd	%xmm9, %xmm2
	mulsd	.LC_four(%rip), %xmm2
	subsd	%xmm2, %xmm1
	movapd	%xmm10, %xmm2
	mulsd	.LC_three(%rip), %xmm2
	addsd	%xmm2, %xmm1
	mulsd	%xmm1, %xmm1
	mulsd	.LC_0p25(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -144(%rbp)	/* b1 */

	/* b2 */
	movapd	%xmm9, %xmm0
	movapd	%xmm10, %xmm1
	addsd	%xmm1, %xmm1
	subsd	%xmm1, %xmm0
	addsd	%xmm11, %xmm0
	mulsd	%xmm0, %xmm0
	mulsd	.LC_13o12(%rip), %xmm0
	movapd	%xmm9, %xmm1
	subsd	%xmm11, %xmm1
	mulsd	%xmm1, %xmm1
	mulsd	.LC_0p25(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -152(%rbp)	/* b2 */

	/* b3 */
	movapd	%xmm10, %xmm0
	movapd	%xmm11, %xmm1
	addsd	%xmm1, %xmm1
	subsd	%xmm1, %xmm0
	addsd	%xmm12, %xmm0
	mulsd	%xmm0, %xmm0
	mulsd	.LC_13o12(%rip), %xmm0
	movapd	%xmm10, %xmm1
	mulsd	.LC_three(%rip), %xmm1
	movapd	%xmm11, %xmm2
	mulsd	.LC_four(%rip), %xmm2
	subsd	%xmm2, %xmm1
	addsd	%xmm12, %xmm1
	mulsd	%xmm1, %xmm1
	mulsd	.LC_0p25(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -160(%rbp)	/* b3 */

	/* tau = |b1 - b3| */
	movsd	-144(%rbp), %xmm0
	subsd	-160(%rbp), %xmm0
	andpd	.LC_absmask(%rip), %xmm0
	movsd	%xmm0, -168(%rbp)

	/* c_k = 1 + tau/(b_k + 1e-36) */
	movsd	.LC_1e36(%rip), %xmm5
	movsd	.LC_one(%rip), %xmm6

	movsd	-144(%rbp), %xmm1
	addsd	%xmm5, %xmm1
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2
	addsd	%xmm6, %xmm2
	movsd	%xmm2, -176(%rbp)	/* c1 */

	movsd	-152(%rbp), %xmm1
	addsd	%xmm5, %xmm1
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2
	addsd	%xmm6, %xmm2
	movsd	%xmm2, -184(%rbp)	/* c2 */

	movsd	-160(%rbp), %xmm1
	addsd	%xmm5, %xmm1
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2
	addsd	%xmm6, %xmm2
	movsd	%xmm2, -192(%rbp)	/* c3 */

	/* ---- right face ---- */
	/* p1 = (2 s0 - 7 s1 + 11 s2)/6 */
	movapd	%xmm8, %xmm0
	mulsd	.LC_two(%rip), %xmm0
	movapd	%xmm9, %xmm1
	mulsd	.LC_seven(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movapd	%xmm10, %xmm1
	mulsd	.LC_eleven(%rip), %xmm1
	addsd	%xmm1, %xmm0
	mulsd	.LC_sixth(%rip), %xmm0
	movsd	%xmm0, -200(%rbp)
	/* p2 = (-s1 + 5 s2 + 2 s3)/6 */
	xorpd	%xmm0, %xmm0
	subsd	%xmm9, %xmm0
	movapd	%xmm10, %xmm1
	mulsd	.LC_five(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movapd	%xmm11, %xmm1
	mulsd	.LC_two(%rip), %xmm1
	addsd	%xmm1, %xmm0
	mulsd	.LC_sixth(%rip), %xmm0
	movsd	%xmm0, -208(%rbp)
	/* p3 = (2 s2 + 5 s3 - s4)/6 */
	movapd	%xmm10, %xmm0
	mulsd	.LC_two(%rip), %xmm0
	movapd	%xmm11, %xmm1
	mulsd	.LC_five(%rip), %xmm1
	addsd	%xmm1, %xmm0
	subsd	%xmm12, %xmm0
	mulsd	.LC_sixth(%rip), %xmm0
	movsd	%xmm0, -216(%rbp)

	movsd	-176(%rbp), %xmm0
	mulsd	.LC_p1(%rip), %xmm0
	movsd	-184(%rbp), %xmm1
	mulsd	.LC_p6(%rip), %xmm1
	movsd	-192(%rbp), %xmm2
	mulsd	.LC_p3(%rip), %xmm2
	movapd	%xmm0, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3
	mulsd	-200(%rbp), %xmm0
	mulsd	-208(%rbp), %xmm1
	mulsd	-216(%rbp), %xmm2
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	divsd	%xmm3, %xmm0
	movsd	%xmm0, -224(%rbp)	/* right */

	/* ---- left face ---- */
	/* p1 = (-s0 + 5 s1 + 2 s2)/6 */
	xorpd	%xmm0, %xmm0
	subsd	%xmm8, %xmm0
	movapd	%xmm9, %xmm1
	mulsd	.LC_five(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movapd	%xmm10, %xmm1
	mulsd	.LC_two(%rip), %xmm1
	addsd	%xmm1, %xmm0
	mulsd	.LC_sixth(%rip), %xmm0
	movsd	%xmm0, -200(%rbp)
	/* p2 = (2 s1 + 5 s2 - s3)/6 */
	movapd	%xmm9, %xmm0
	mulsd	.LC_two(%rip), %xmm0
	movapd	%xmm10, %xmm1
	mulsd	.LC_five(%rip), %xmm1
	addsd	%xmm1, %xmm0
	subsd	%xmm11, %xmm0
	mulsd	.LC_sixth(%rip), %xmm0
	movsd	%xmm0, -208(%rbp)
	/* p3 = (11 s2 - 7 s3 + 2 s4)/6 */
	movapd	%xmm10, %xmm0
	mulsd	.LC_eleven(%rip), %xmm0
	movapd	%xmm11, %xmm1
	mulsd	.LC_seven(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movapd	%xmm12, %xmm1
	mulsd	.LC_two(%rip), %xmm1
	addsd	%xmm1, %xmm0
	mulsd	.LC_sixth(%rip), %xmm0
	movsd	%xmm0, -216(%rbp)

	movsd	-176(%rbp), %xmm0
	mulsd	.LC_p3(%rip), %xmm0
	movsd	-184(%rbp), %xmm1
	mulsd	.LC_p6(%rip), %xmm1
	movsd	-192(%rbp), %xmm2
	mulsd	.LC_p1(%rip), %xmm2
	movapd	%xmm0, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3
	mulsd	-200(%rbp), %xmm0
	mulsd	-208(%rbp), %xmm1
	mulsd	-216(%rbp), %xmm2
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	divsd	%xmm3, %xmm0
	movsd	%xmm0, -232(%rbp)	/* left */

	/* flatten mix: val = coeff*val + (1-coeff)*s2 */
	movsd	-112(%rbp), %xmm4
	movsd	.LC_one(%rip), %xmm5
	subsd	%xmm4, %xmm5
	movapd	%xmm5, %xmm6
	mulsd	%xmm10, %xmm6		/* (1-coeff)*s2 */

	movsd	-224(%rbp), %xmm0
	mulsd	%xmm4, %xmm0
	addsd	%xmm6, %xmm0		/* right */
	movsd	-232(%rbp), %xmm1
	mulsd	%xmm4, %xmm1
	addsd	%xmm6, %xmm1		/* left */

	/* monotonicity */
	movapd	%xmm0, %xmm2
	subsd	%xmm10, %xmm2
	movapd	%xmm10, %xmm3
	subsd	%xmm1, %xmm3
	mulsd	%xmm3, %xmm2
	xorpd	%xmm7, %xmm7
	comisd	%xmm7, %xmm2
	ja	.Lmono_ok
	movapd	%xmm10, %xmm0
	movapd	%xmm10, %xmm1
.Lmono_ok:
	movq	%r10, %rax
	shlq	$3, %rax
	movsd	%xmm0, (%r12,%rax)	/* right at [v] */
	movsd	%xmm1, 56(%r12,%rax)	/* left at [7+v] */

	incq	%r10
	cmpq	$7, %r10
	jl	.Lvar_loop

	/* floors */
	movsd	-56(%rbp), %xmm0	/* smalldens */
	movsd	-64(%rbp), %xmm1	/* smallpres */
	movsd	0(%r12), %xmm2
	maxsd	%xmm0, %xmm2
	movsd	%xmm2, 0(%r12)
	movsd	32(%r12), %xmm2
	maxsd	%xmm1, %xmm2
	movsd	%xmm2, 32(%r12)
	movsd	56(%r12), %xmm2
	maxsd	%xmm0, %xmm2
	movsd	%xmm2, 56(%r12)
	movsd	88(%r12), %xmm2
	maxsd	%xmm1, %xmm2
	movsd	%xmm2, 88(%r12)
	ret

	.size	ni_faceflux, .-ni_faceflux
	.section	.note.GNU-stack,"",@progbits
