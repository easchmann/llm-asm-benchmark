/*  spark_faceflux : WENO reconstruction + HLL/HLLC Riemann solver + art. visc.
 *
 *  void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                      double tiny, double smalldens, double smallpres,
 *                      double cvisc, double *flux)
 *
 *  rdi = n, rsi = q, rdx = shock, rcx = hybrid, r8 = flux,
 *  xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
 *
 *  Everything is inlined (no calls).  Plain SSE2 scalar arithmetic is used so
 *  that the floating point operation order matches the reference C exactly.
 */

	.text
	.globl	spark_faceflux
	.type	spark_faceflux, @function

/* ---- stack frame layout (rbp relative) ---------------------------------
 * After "push rbp; mov rsp,rbp" five callee-saved registers are pushed, so
 * the bytes -8(%rbp) .. -40(%rbp) are occupied by them.  All local storage
 * therefore starts at -64(%rbp) and grows downward.
 */
	.set	PREVP , -128		/* double prevp[7]  -128 .. -80 */
	.set	QMA   , -192		/* double qm[7]     -192 .. -144 */
	.set	QPA   , -256		/* double qp[7]     -256 .. -208 */
	.set	ULA   , -304		/* double UL[5]     -304 .. -272 */
	.set	URA   , -352		/* double UR[5]                  */
	.set	FLA   , -400		/* double FL[5]                  */
	.set	FRA   , -448		/* double FR[5]                  */
	.set	USA   , -496		/* double US[5]                  */
	.set	TINYV , -504
	.set	SDENS , -512
	.set	SPRES , -520
	.set	CVISCV, -528
	.set	NNV   , -536
	.set	SHKV  , -544
	.set	HYBV  , -552
	.set	FLUXV , -560
	.set	FVAL  , -568		/* flattening result for current cell */
	.set	SLV   , -576
	.set	SRV   , -584
	.set	QSV   , -592
	.set	PSV   , -600
	.set	SV    , -608
	.set	UPV   , -616

spark_faceflux:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$648, %rsp		/* rsp = rbp-688 (16-byte aligned) */

	movq	%rdi, NNV(%rbp)
	movq	%rdx, SHKV(%rbp)
	movq	%rcx, HYBV(%rbp)
	movq	%r8,  FLUXV(%rbp)
	movsd	%xmm0, TINYV(%rbp)
	movsd	%xmm1, SDENS(%rbp)
	movsd	%xmm2, SPRES(%rbp)
	movsd	%xmm3, CVISCV(%rbp)

	leaq	224(%rsi), %r13		/* r13 = &Q(0,0) : q + 56*4          */
	movq	$-1, %rbx		/* c = -1                            */

/* ======================================================================== */
.Lloop:
/* ---------------------- flattening(q, c) -> FVAL ------------------------ */
	imulq	$56, %rbx, %rax
	addq	%r13, %rax
	subq	$56, %rax		/* rax = &Q(c-1,0)  (ii = c-1)       */
	movsd	.LCone(%rip), %xmm7	/* m = 1.0                           */
	movl	$3, %ecx
.Lflatloop:
	movsd	88(%rax), %xmm0		/* P(ii+1)                           */
	subsd	-24(%rax), %xmm0	/* - P(ii-1)  = dp                   */
	andpd	.LCabs(%rip), %xmm0	/* ad                                */
	movsd	144(%rax), %xmm1	/* P(ii+2)                           */
	subsd	-80(%rax), %xmm1	/* - P(ii-2)  = dp2                  */
	andpd	.LCabs(%rip), %xmm1	/* ad2                               */
	maxsd	.LCe99(%rip), %xmm1	/* (ad2 > 1e-99) ? ad2 : 1e-99       */
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2		/* beta                              */
	movsd	40(%rax), %xmm3		/* GAMC(ii)                          */
	mulsd	32(%rax), %xmm3		/* * PRES(ii)                        */
	movapd	%xmm0, %xmm4
	divsd	%xmm3, %xmm4		/* z                                 */
	movsd	.LC085(%rip), %xmm5
	subsd	%xmm2, %xmm5		/* 0.85 - beta                       */
	divsd	.LCfden(%rip), %xmm5	/* / (0.85-0.75)                     */
	minsd	.LCone(%rip), %xmm5	/* f = f<1 ? f : 1                   */
	maxsd	.LCzero(%rip), %xmm5	/* f = f>0 ? f : 0                   */
	movsd	64(%rax), %xmm6		/* VELX(ii+1)                        */
	comisd	-48(%rax), %xmm6	/* vs VELX(ii-1)                     */
	jnb	.Lflatelse
	movsd	.LC075(%rip), %xmm1
	subsd	%xmm4, %xmm1		/* 0.75 - z                          */
	divsd	.LChalf(%rip), %xmm1	/* / (0.75-0.25)                     */
	minsd	.LCone(%rip), %xmm1	/* fz = fz<1 ? fz : 1                */
	maxsd	%xmm1, %xmm5		/* f = f>fz ? f : fz                 */
	jmp	.Lflatmin
.Lflatelse:
	movsd	.LCone(%rip), %xmm5	/* f = 1.0                           */
.Lflatmin:
	minsd	%xmm5, %xmm7		/* m = m<f ? m : f                   */
	addq	$56, %rax
	decl	%ecx
	jnz	.Lflatloop
	movsd	%xmm7, FVAL(%rbp)

/* ------------------- reconstruct(q, c, f, ...) -> qm, qp ---------------- */
	imulq	$56, %rbx, %rax
	addq	%r13, %rax		/* rax = &Q(c,0)                     */
	xorl	%ecx, %ecx		/* v = 0                             */
.Lrecloop:
	movsd	-112(%rax,%rcx,8), %xmm0	/* s0 = Q(c-2,v)             */
	movsd	-56(%rax,%rcx,8), %xmm1		/* s1                        */
	movsd	(%rax,%rcx,8), %xmm2		/* s2                        */
	movsd	56(%rax,%rcx,8), %xmm3		/* s3                        */
	movsd	112(%rax,%rcx,8), %xmm4		/* s4                        */

	/* --- b1 --- */
	movapd	%xmm1, %xmm8
	mulsd	.LCtwo(%rip), %xmm8
	movapd	%xmm0, %xmm9
	subsd	%xmm8, %xmm9
	addsd	%xmm2, %xmm9		/* t = s0 - 2 s1 + s2                */
	mulsd	%xmm9, %xmm9
	mulsd	.LC13_12(%rip), %xmm9
	movapd	%xmm1, %xmm8
	mulsd	.LCfour(%rip), %xmm8
	movapd	%xmm0, %xmm5
	subsd	%xmm8, %xmm5
	movapd	%xmm2, %xmm8
	mulsd	.LCthree(%rip), %xmm8
	addsd	%xmm8, %xmm5		/* u = s0 - 4 s1 + 3 s2              */
	mulsd	%xmm5, %xmm5
	mulsd	.LCquarter(%rip), %xmm5
	addsd	%xmm9, %xmm5		/* b1                                */

	/* --- b2 --- */
	movapd	%xmm2, %xmm8
	mulsd	.LCtwo(%rip), %xmm8
	movapd	%xmm1, %xmm9
	subsd	%xmm8, %xmm9
	addsd	%xmm3, %xmm9		/* t = s1 - 2 s2 + s3                */
	mulsd	%xmm9, %xmm9
	mulsd	.LC13_12(%rip), %xmm9
	movapd	%xmm1, %xmm6
	subsd	%xmm3, %xmm6		/* u = s1 - s3                       */
	mulsd	%xmm6, %xmm6
	mulsd	.LCquarter(%rip), %xmm6
	addsd	%xmm9, %xmm6		/* b2                                */

	/* --- b3 --- */
	movapd	%xmm3, %xmm8
	mulsd	.LCtwo(%rip), %xmm8
	movapd	%xmm2, %xmm9
	subsd	%xmm8, %xmm9
	addsd	%xmm4, %xmm9		/* t = s2 - 2 s3 + s4                */
	mulsd	%xmm9, %xmm9
	mulsd	.LC13_12(%rip), %xmm9
	movapd	%xmm2, %xmm7
	mulsd	.LCthree(%rip), %xmm7
	movapd	%xmm3, %xmm8
	mulsd	.LCfour(%rip), %xmm8
	subsd	%xmm8, %xmm7
	addsd	%xmm4, %xmm7		/* u = 3 s2 - 4 s3 + s4              */
	mulsd	%xmm7, %xmm7
	mulsd	.LCquarter(%rip), %xmm7
	addsd	%xmm9, %xmm7		/* b3                                */

	/* --- tau, weights --- */
	movapd	%xmm5, %xmm10
	subsd	%xmm7, %xmm10
	andpd	.LCabs(%rip), %xmm10	/* tau = |b1-b3|                     */

	addsd	.LCe36(%rip), %xmm5
	movapd	%xmm10, %xmm9
	divsd	%xmm5, %xmm9
	movsd	.LCone(%rip), %xmm5
	addsd	%xmm9, %xmm5		/* b1 = 1 + tau/(b1+1e-36)           */
	addsd	.LCe36(%rip), %xmm6
	movapd	%xmm10, %xmm9
	divsd	%xmm6, %xmm9
	movsd	.LCone(%rip), %xmm6
	addsd	%xmm9, %xmm6		/* b2                                */
	addsd	.LCe36(%rip), %xmm7
	movapd	%xmm10, %xmm9
	divsd	%xmm7, %xmm9
	movsd	.LCone(%rip), %xmm7
	addsd	%xmm9, %xmm7		/* b3                                */

	/* --- polynomials for "up" --- */
	movapd	%xmm0, %xmm11
	mulsd	.LC_2_6(%rip), %xmm11
	movapd	%xmm1, %xmm8
	mulsd	.LC_m7_6(%rip), %xmm8
	addsd	%xmm8, %xmm11
	movapd	%xmm2, %xmm8
	mulsd	.LC_11_6(%rip), %xmm8
	addsd	%xmm8, %xmm11		/* P1                                */

	movapd	%xmm1, %xmm12
	mulsd	.LC_m1_6(%rip), %xmm12
	movapd	%xmm2, %xmm8
	mulsd	.LC_5_6(%rip), %xmm8
	addsd	%xmm8, %xmm12
	movapd	%xmm3, %xmm8
	mulsd	.LC_2_6(%rip), %xmm8
	addsd	%xmm8, %xmm12		/* P2                                */

	movapd	%xmm2, %xmm13
	mulsd	.LC_2_6(%rip), %xmm13
	movapd	%xmm3, %xmm8
	mulsd	.LC_5_6(%rip), %xmm8
	addsd	%xmm8, %xmm13
	movapd	%xmm4, %xmm8
	mulsd	.LC_m1_6(%rip), %xmm8
	addsd	%xmm8, %xmm13		/* P3                                */

	movapd	%xmm5, %xmm8
	mulsd	.LC01(%rip), %xmm8	/* a1 = 0.1 b1                       */
	movapd	%xmm6, %xmm9
	mulsd	.LC06(%rip), %xmm9	/* a2 = 0.6 b2                       */
	movapd	%xmm7, %xmm10
	mulsd	.LC03(%rip), %xmm10	/* a3 = 0.3 b3                       */
	movapd	%xmm8, %xmm14
	addsd	%xmm9, %xmm14
	addsd	%xmm10, %xmm14
	movsd	.LCone(%rip), %xmm15
	divsd	%xmm14, %xmm15		/* inv                               */
	mulsd	%xmm15, %xmm8
	mulsd	%xmm11, %xmm8
	mulsd	%xmm15, %xmm9
	mulsd	%xmm12, %xmm9
	addsd	%xmm9, %xmm8
	mulsd	%xmm15, %xmm10
	mulsd	%xmm13, %xmm10
	addsd	%xmm10, %xmm8		/* up (raw)                          */
	movsd	FVAL(%rbp), %xmm14
	mulsd	%xmm14, %xmm8		/* f*up                              */
	movsd	.LCone(%rip), %xmm15
	subsd	%xmm14, %xmm15
	mulsd	%xmm2, %xmm15		/* (1-f)*s2                          */
	addsd	%xmm15, %xmm8
	movsd	%xmm8, UPV(%rbp)	/* up                                */

	/* --- polynomials for "um" --- */
	movapd	%xmm0, %xmm11
	mulsd	.LC_m1_6(%rip), %xmm11
	movapd	%xmm1, %xmm8
	mulsd	.LC_5_6(%rip), %xmm8
	addsd	%xmm8, %xmm11
	movapd	%xmm2, %xmm8
	mulsd	.LC_2_6(%rip), %xmm8
	addsd	%xmm8, %xmm11		/* P1'                               */

	movapd	%xmm1, %xmm12
	mulsd	.LC_2_6(%rip), %xmm12
	movapd	%xmm2, %xmm8
	mulsd	.LC_5_6(%rip), %xmm8
	addsd	%xmm8, %xmm12
	movapd	%xmm3, %xmm8
	mulsd	.LC_m1_6(%rip), %xmm8
	addsd	%xmm8, %xmm12		/* P2'                               */

	movapd	%xmm2, %xmm13
	mulsd	.LC_11_6(%rip), %xmm13
	movapd	%xmm3, %xmm8
	mulsd	.LC_m7_6(%rip), %xmm8
	addsd	%xmm8, %xmm13
	movapd	%xmm4, %xmm8
	mulsd	.LC_2_6(%rip), %xmm8
	addsd	%xmm8, %xmm13		/* P3'                               */

	movapd	%xmm5, %xmm8
	mulsd	.LC03(%rip), %xmm8	/* a1 = 0.3 b1                       */
	movapd	%xmm6, %xmm9
	mulsd	.LC06(%rip), %xmm9	/* a2 = 0.6 b2                       */
	movapd	%xmm7, %xmm10
	mulsd	.LC01(%rip), %xmm10	/* a3 = 0.1 b3                       */
	movapd	%xmm8, %xmm14
	addsd	%xmm9, %xmm14
	addsd	%xmm10, %xmm14
	movsd	.LCone(%rip), %xmm15
	divsd	%xmm14, %xmm15
	mulsd	%xmm15, %xmm8
	mulsd	%xmm11, %xmm8
	mulsd	%xmm15, %xmm9
	mulsd	%xmm12, %xmm9
	addsd	%xmm9, %xmm8
	mulsd	%xmm15, %xmm10
	mulsd	%xmm13, %xmm10
	addsd	%xmm10, %xmm8		/* um (raw)                          */
	movsd	FVAL(%rbp), %xmm14
	mulsd	%xmm14, %xmm8
	movsd	.LCone(%rip), %xmm15
	subsd	%xmm14, %xmm15
	mulsd	%xmm2, %xmm15
	addsd	%xmm15, %xmm8		/* um                                */

	/* --- monotonicity check --- */
	movsd	UPV(%rbp), %xmm9	/* up                                */
	movapd	%xmm9, %xmm10
	subsd	%xmm2, %xmm10		/* up - s2                           */
	movapd	%xmm2, %xmm11
	subsd	%xmm8, %xmm11		/* s2 - um                           */
	mulsd	%xmm11, %xmm10
	xorpd	%xmm12, %xmm12
	comisd	%xmm12, %xmm10
	ja	.Lrecok
	movapd	%xmm2, %xmm9
	movapd	%xmm2, %xmm8
.Lrecok:
	movsd	%xmm9, QPA(%rbp,%rcx,8)
	movsd	%xmm8, QMA(%rbp,%rcx,8)
	incq	%rcx
	cmpq	$7, %rcx
	jl	.Lrecloop

	/* --- floors --- */
	movsd	QPA+0(%rbp), %xmm0
	maxsd	SDENS(%rbp), %xmm0
	movsd	%xmm0, QPA+0(%rbp)
	movsd	QPA+32(%rbp), %xmm0
	maxsd	SPRES(%rbp), %xmm0
	movsd	%xmm0, QPA+32(%rbp)
	movsd	QMA+0(%rbp), %xmm0
	maxsd	SDENS(%rbp), %xmm0
	movsd	%xmm0, QMA+0(%rbp)
	movsd	QMA+32(%rbp), %xmm0
	maxsd	SPRES(%rbp), %xmm0
	movsd	%xmm0, QMA+32(%rbp)

/* ------------------------------ face part ------------------------------ */
	testq	%rbx, %rbx
	js	.Lskipface

	xorl	%r9d, %r9d		/* hll flag                          */
	cmpq	$0, HYBV(%rbp)
	je	.Lhllset
	movq	SHKV(%rbp), %rdx
	cmpq	$0, (%rdx,%rbx,8)	/* shock[c]                          */
	jne	.Lsethll
	cmpq	$0, 8(%rdx,%rbx,8)	/* shock[c+1]                        */
	je	.Lhllset
.Lsethll:
	movl	$1, %r9d
.Lhllset:
	movq	FLUXV(%rbp), %r14
	imulq	$40, %rbx, %rax
	addq	%rax, %r14		/* F = flux + 5*c                    */
	leaq	PREVP(%rbp), %r10	/* L                                 */
	leaq	QMA(%rbp), %r11		/* R                                 */

	/* --- degenerate state test --- */
	movsd	TINYV(%rbp), %xmm14
	xorpd	%xmm15, %xmm15
	movsd	(%r10), %xmm0
	comisd	%xmm14, %xmm0
	jnb	.Lt1
	comisd	%xmm15, %xmm0
	ja	.Lrzero
.Lt1:
	movsd	(%r11), %xmm0
	comisd	%xmm14, %xmm0
	jnb	.Lt2
	comisd	%xmm15, %xmm0
	ja	.Lrzero
.Lt2:
	movsd	32(%r10), %xmm0
	comisd	%xmm14, %xmm0
	jnb	.Lt3
	comisd	%xmm15, %xmm0
	ja	.Lrzero
.Lt3:
	movsd	32(%r11), %xmm0
	comisd	%xmm14, %xmm0
	jnb	.Lt4
	comisd	%xmm15, %xmm0
	ja	.Lrzero
.Lt4:
	/* --- sound speeds and signal speeds --- */
	movsd	40(%r10), %xmm0
	mulsd	32(%r10), %xmm0
	divsd	(%r10), %xmm0
	sqrtsd	%xmm0, %xmm0		/* cL                                */
	movsd	40(%r11), %xmm1
	mulsd	32(%r11), %xmm1
	divsd	(%r11), %xmm1
	sqrtsd	%xmm1, %xmm1		/* cR                                */
	movsd	8(%r10), %xmm2		/* uL                                */
	movsd	8(%r11), %xmm3		/* uR                                */
	movapd	%xmm2, %xmm4
	subsd	%xmm0, %xmm4
	movapd	%xmm3, %xmm5
	subsd	%xmm1, %xmm5
	minsd	%xmm5, %xmm4
	movsd	%xmm4, SLV(%rbp)	/* SL                                */
	movapd	%xmm2, %xmm4
	addsd	%xmm0, %xmm4
	movapd	%xmm3, %xmm5
	addsd	%xmm1, %xmm5
	maxsd	%xmm5, %xmm4
	movsd	%xmm4, SRV(%rbp)	/* SR                                */

	/* --- UL, FL --- */
	movsd	(%r10), %xmm0
	movsd	%xmm0, ULA+0(%rbp)
	movsd	8(%r10), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, ULA+8(%rbp)
	movsd	16(%r10), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, ULA+16(%rbp)
	movsd	24(%r10), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, ULA+24(%rbp)
	movsd	8(%r10), %xmm2
	mulsd	%xmm2, %xmm2
	movsd	16(%r10), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	movsd	24(%r10), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2		/* u2L                               */
	movsd	.LChalf(%rip), %xmm3
	mulsd	%xmm0, %xmm3
	mulsd	%xmm2, %xmm3
	addsd	48(%r10), %xmm3
	movsd	%xmm3, ULA+32(%rbp)

	movsd	(%r10), %xmm0
	mulsd	8(%r10), %xmm0		/* FL[0]                             */
	movsd	%xmm0, FLA+0(%rbp)
	movapd	%xmm0, %xmm1
	mulsd	8(%r10), %xmm1
	addsd	32(%r10), %xmm1
	movsd	%xmm1, FLA+8(%rbp)
	movapd	%xmm0, %xmm1
	mulsd	16(%r10), %xmm1
	movsd	%xmm1, FLA+16(%rbp)
	movapd	%xmm0, %xmm1
	mulsd	24(%r10), %xmm1
	movsd	%xmm1, FLA+24(%rbp)
	movsd	ULA+32(%rbp), %xmm1
	addsd	32(%r10), %xmm1
	mulsd	8(%r10), %xmm1
	movsd	%xmm1, FLA+32(%rbp)

	/* --- UR, FR --- */
	movsd	(%r11), %xmm0
	movsd	%xmm0, URA+0(%rbp)
	movsd	8(%r11), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, URA+8(%rbp)
	movsd	16(%r11), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, URA+16(%rbp)
	movsd	24(%r11), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, URA+24(%rbp)
	movsd	8(%r11), %xmm2
	mulsd	%xmm2, %xmm2
	movsd	16(%r11), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	movsd	24(%r11), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2		/* u2R                               */
	movsd	.LChalf(%rip), %xmm3
	mulsd	%xmm0, %xmm3
	mulsd	%xmm2, %xmm3
	addsd	48(%r11), %xmm3
	movsd	%xmm3, URA+32(%rbp)

	movsd	(%r11), %xmm0
	mulsd	8(%r11), %xmm0		/* FR[0]                             */
	movsd	%xmm0, FRA+0(%rbp)
	movapd	%xmm0, %xmm1
	mulsd	8(%r11), %xmm1
	addsd	32(%r11), %xmm1
	movsd	%xmm1, FRA+8(%rbp)
	movapd	%xmm0, %xmm1
	mulsd	16(%r11), %xmm1
	movsd	%xmm1, FRA+16(%rbp)
	movapd	%xmm0, %xmm1
	mulsd	24(%r11), %xmm1
	movsd	%xmm1, FRA+24(%rbp)
	movsd	URA+32(%rbp), %xmm1
	addsd	32(%r11), %xmm1
	mulsd	8(%r11), %xmm1
	movsd	%xmm1, FRA+32(%rbp)

	testl	%r9d, %r9d
	je	.Lhllc

	/* ============================ HLL ============================== */
	xorpd	%xmm15, %xmm15
	movsd	SLV(%rbp), %xmm8
	comisd	%xmm15, %xmm8
	ja	.LcopyFL
	movsd	SRV(%rbp), %xmm9
	comisd	%xmm15, %xmm9
	jb	.LcopyFR
	movapd	%xmm9, %xmm12
	mulsd	%xmm8, %xmm12		/* SR*SL                             */
	movapd	%xmm9, %xmm13
	subsd	%xmm8, %xmm13		/* SR-SL                             */
	xorl	%ecx, %ecx
.Lhllloop:
	movsd	FLA(%rbp,%rcx,8), %xmm0
	mulsd	%xmm9, %xmm0
	movsd	FRA(%rbp,%rcx,8), %xmm1
	mulsd	%xmm8, %xmm1
	subsd	%xmm1, %xmm0
	movsd	URA(%rbp,%rcx,8), %xmm2
	subsd	ULA(%rbp,%rcx,8), %xmm2
	mulsd	%xmm12, %xmm2
	addsd	%xmm2, %xmm0
	divsd	%xmm13, %xmm0
	movsd	%xmm0, (%r14,%rcx,8)
	incq	%rcx
	cmpq	$5, %rcx
	jl	.Lhllloop
	jmp	.Lvisc

	/* ============================ HLLC ============================= */
.Lhllc:
	xorpd	%xmm15, %xmm15
	movsd	SLV(%rbp), %xmm8
	comisd	%xmm15, %xmm8
	jnb	.LcopyFL		/* SL >= 0                           */

	movsd	(%r11), %xmm0
	mulsd	8(%r11), %xmm0		/* rR*uR                             */
	movsd	SRV(%rbp), %xmm1
	subsd	8(%r11), %xmm1		/* nR = SR-uR                        */
	mulsd	%xmm1, %xmm0		/* A                                 */
	movsd	(%r10), %xmm2
	mulsd	8(%r10), %xmm2		/* rL*uL                             */
	movapd	%xmm8, %xmm3
	subsd	8(%r10), %xmm3		/* nL = SL-uL                        */
	mulsd	%xmm3, %xmm2		/* B                                 */
	subsd	%xmm2, %xmm0
	addsd	32(%r10), %xmm0
	subsd	32(%r11), %xmm0		/* numerator                         */
	movsd	(%r11), %xmm4
	mulsd	%xmm1, %xmm4
	movsd	(%r10), %xmm5
	mulsd	%xmm3, %xmm5		/* rL*nL                             */
	subsd	%xmm5, %xmm4		/* denominator                       */
	divsd	%xmm4, %xmm0		/* qs                                */
	movsd	%xmm0, QSV(%rbp)
	movapd	%xmm0, %xmm6
	subsd	8(%r10), %xmm6		/* qs-uL                             */
	mulsd	%xmm6, %xmm5
	addsd	32(%r10), %xmm5		/* ps                                */
	movsd	%xmm5, PSV(%rbp)

	comisd	%xmm15, %xmm0
	jb	.LhllcR			/* qs < 0                            */

	/* ---- left star state ---- */
	movsd	%xmm8, SV(%rbp)		/* S = SL                            */
	movapd	%xmm8, %xmm9
	subsd	%xmm0, %xmm9		/* dL                                */
	leaq	ULA(%rbp), %r15
	leaq	FLA(%rbp), %rdi
	movsd	ULA+0(%rbp), %xmm10
	mulsd	%xmm3, %xmm10
	divsd	%xmm9, %xmm10
	movsd	%xmm10, USA+0(%rbp)
	mulsd	%xmm0, %xmm10
	movsd	%xmm10, USA+8(%rbp)
	movsd	ULA+16(%rbp), %xmm10
	mulsd	%xmm3, %xmm10
	divsd	%xmm9, %xmm10
	movsd	%xmm10, USA+16(%rbp)
	movsd	ULA+24(%rbp), %xmm10
	mulsd	%xmm3, %xmm10
	divsd	%xmm9, %xmm10
	movsd	%xmm10, USA+24(%rbp)
	movsd	ULA+32(%rbp), %xmm10
	mulsd	%xmm3, %xmm10
	divsd	%xmm9, %xmm10
	movapd	%xmm5, %xmm11
	mulsd	%xmm0, %xmm11		/* ps*qs                             */
	movsd	32(%r10), %xmm12
	mulsd	8(%r10), %xmm12		/* pL*uL                             */
	subsd	%xmm12, %xmm11
	divsd	%xmm9, %xmm11
	addsd	%xmm11, %xmm10
	movsd	%xmm10, USA+32(%rbp)
	jmp	.Lhllcfin

	/* ---- right star state ---- */
.LhllcR:
	movsd	SRV(%rbp), %xmm9
	comisd	%xmm15, %xmm9
	jb	.LcopyFR		/* SR < 0                            */
	movsd	%xmm9, SV(%rbp)		/* S = SR                            */
	movapd	%xmm9, %xmm13
	subsd	%xmm0, %xmm13		/* dR                                */
	leaq	URA(%rbp), %r15
	leaq	FRA(%rbp), %rdi
	movsd	URA+0(%rbp), %xmm10
	mulsd	%xmm1, %xmm10
	divsd	%xmm13, %xmm10
	movsd	%xmm10, USA+0(%rbp)
	mulsd	%xmm0, %xmm10
	movsd	%xmm10, USA+8(%rbp)
	movsd	URA+16(%rbp), %xmm10
	mulsd	%xmm1, %xmm10
	divsd	%xmm13, %xmm10
	movsd	%xmm10, USA+16(%rbp)
	movsd	URA+24(%rbp), %xmm10
	mulsd	%xmm1, %xmm10
	divsd	%xmm13, %xmm10
	movsd	%xmm10, USA+24(%rbp)
	movsd	URA+32(%rbp), %xmm10
	mulsd	%xmm1, %xmm10
	divsd	%xmm13, %xmm10
	movapd	%xmm5, %xmm11
	mulsd	%xmm0, %xmm11		/* ps*qs                             */
	movsd	32(%r11), %xmm12
	mulsd	8(%r11), %xmm12		/* pR*uR                             */
	subsd	%xmm12, %xmm11
	divsd	%xmm13, %xmm11
	addsd	%xmm11, %xmm10
	movsd	%xmm10, USA+32(%rbp)

.Lhllcfin:
	movsd	SV(%rbp), %xmm13
	xorl	%ecx, %ecx
.Lhllcloop:
	movsd	USA(%rbp,%rcx,8), %xmm0
	subsd	(%r15,%rcx,8), %xmm0
	mulsd	%xmm13, %xmm0
	addsd	(%rdi,%rcx,8), %xmm0
	movsd	%xmm0, (%r14,%rcx,8)
	incq	%rcx
	cmpq	$5, %rcx
	jl	.Lhllcloop
	jmp	.Lvisc

	/* ---- helpers ---- */
.LcopyFL:
	leaq	FLA(%rbp), %rdi
	jmp	.Lcopy5
.LcopyFR:
	leaq	FRA(%rbp), %rdi
.Lcopy5:
	xorl	%ecx, %ecx
.Lcopy5l:
	movsd	(%rdi,%rcx,8), %xmm0
	movsd	%xmm0, (%r14,%rcx,8)
	incq	%rcx
	cmpq	$5, %rcx
	jl	.Lcopy5l
	jmp	.Lvisc
.Lrzero:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, (%r14)
	movsd	%xmm0, 8(%r14)
	movsd	%xmm0, 16(%r14)
	movsd	%xmm0, 24(%r14)
	movsd	%xmm0, 32(%r14)

/* ------------------------ artificial viscosity ------------------------- */
.Lvisc:
	imulq	$56, %rbx, %rax
	addq	%r13, %rax		/* b = &Q(c,0)                       */
	leaq	-56(%rax), %rdx		/* a = &Q(c-1,0)                     */
	movsd	8(%rax), %xmm0
	subsd	8(%rdx), %xmm0
	xorpd	.LCsgn(%rip), %xmm0	/* d = -(b.vx - a.vx)                */
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0		/* d>0 ? d : 0                       */
	movsd	CVISCV(%rbp), %xmm1
	mulsd	%xmm0, %xmm1		/* avisc                             */

	movsd	8(%rdx), %xmm2
	mulsd	%xmm2, %xmm2
	movsd	16(%rdx), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	movsd	24(%rdx), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	movsd	(%rdx), %xmm4
	mulsd	.LChalf(%rip), %xmm4
	mulsd	%xmm2, %xmm4
	addsd	48(%rdx), %xmm4		/* ea                                */

	movsd	8(%rax), %xmm2
	mulsd	%xmm2, %xmm2
	movsd	16(%rax), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	movsd	24(%rax), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	movsd	(%rax), %xmm5
	mulsd	.LChalf(%rip), %xmm5
	mulsd	%xmm2, %xmm5
	addsd	48(%rax), %xmm5		/* eb                                */

	movsd	(%rdx), %xmm6
	subsd	(%rax), %xmm6
	mulsd	%xmm1, %xmm6
	addsd	(%r14), %xmm6
	movsd	%xmm6, (%r14)

	movsd	(%rdx), %xmm6
	mulsd	8(%rdx), %xmm6
	movsd	(%rax), %xmm7
	mulsd	8(%rax), %xmm7
	subsd	%xmm7, %xmm6
	mulsd	%xmm1, %xmm6
	addsd	8(%r14), %xmm6
	movsd	%xmm6, 8(%r14)

	movsd	(%rdx), %xmm6
	mulsd	16(%rdx), %xmm6
	movsd	(%rax), %xmm7
	mulsd	16(%rax), %xmm7
	subsd	%xmm7, %xmm6
	mulsd	%xmm1, %xmm6
	addsd	16(%r14), %xmm6
	movsd	%xmm6, 16(%r14)

	movsd	(%rdx), %xmm6
	mulsd	24(%rdx), %xmm6
	movsd	(%rax), %xmm7
	mulsd	24(%rax), %xmm7
	subsd	%xmm7, %xmm6
	mulsd	%xmm1, %xmm6
	addsd	24(%r14), %xmm6
	movsd	%xmm6, 24(%r14)

	subsd	%xmm5, %xmm4
	mulsd	%xmm1, %xmm4
	addsd	32(%r14), %xmm4
	movsd	%xmm4, 32(%r14)

/* ------------------------- prevp = qp; next c -------------------------- */
.Lskipface:
	movups	QPA+0(%rbp), %xmm0
	movups	%xmm0, PREVP+0(%rbp)
	movups	QPA+16(%rbp), %xmm0
	movups	%xmm0, PREVP+16(%rbp)
	movups	QPA+32(%rbp), %xmm0
	movups	%xmm0, PREVP+32(%rbp)
	movsd	QPA+48(%rbp), %xmm0
	movsd	%xmm0, PREVP+48(%rbp)

	incq	%rbx
	movq	NNV(%rbp), %rax
	cmpq	%rax, %rbx
	jle	.Lloop

	addq	$648, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	spark_faceflux, .-spark_faceflux

/* ========================== constants ================================== */
	.section	.rodata
	.p2align	4
.LCabs:		.quad	0x7fffffffffffffff, 0x7fffffffffffffff
.LCsgn:		.quad	0x8000000000000000, 0x8000000000000000
.LCzero:	.quad	0x0000000000000000
.LCone:		.quad	0x3ff0000000000000	/*  1.0      */
.LCtwo:		.quad	0x4000000000000000	/*  2.0      */
.LCthree:	.quad	0x4008000000000000	/*  3.0      */
.LCfour:	.quad	0x4010000000000000	/*  4.0      */
.LChalf:	.quad	0x3fe0000000000000	/*  0.5      */
.LCquarter:	.quad	0x3fd0000000000000	/*  0.25     */
.LC13_12:	.quad	0x3ff1555555555555	/*  13.0/12.0 */
.LC01:		.quad	0x3fb999999999999a	/*  0.1      */
.LC03:		.quad	0x3fd3333333333333	/*  0.3      */
.LC06:		.quad	0x3fe3333333333333	/*  0.6      */
.LC075:		.quad	0x3fe8000000000000	/*  0.75     */
.LC085:		.quad	0x3feb333333333333	/*  0.85     */
.LCfden:	.quad	0x3fb9999999999998	/*  0.85-0.75 */
.LC_2_6:	.quad	0x3fd5555555555555	/*   2.0/6.0 */
.LC_5_6:	.quad	0x3feaaaaaaaaaaaab	/*   5.0/6.0 */
.LC_11_6:	.quad	0x3ffd555555555555	/*  11.0/6.0 */
.LC_m1_6:	.quad	0xbfc5555555555555	/*  -1.0/6.0 */
.LC_m7_6:	.quad	0xbff2aaaaaaaaaaab	/*  -7.0/6.0 */
.LCe36:		.double	1e-36
.LCe99:		.double	1e-99
	.section	.note.GNU-stack,"",@progbits
