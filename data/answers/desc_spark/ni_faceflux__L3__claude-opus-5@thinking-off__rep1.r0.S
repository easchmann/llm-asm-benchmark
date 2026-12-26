/* ni_faceflux: x86-64 System V, AT&T syntax
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres,
 *                  double cvisc, double *flux)
 *
 * Integer args: rdi=n, rsi=q, rdx=shock, rcx=hybrid
 * Double args:  xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc
 * Stack:        8(%rsp)=flux  (after push of return address: at entry 8(%rsp))
 *
 * Scalar double implementation (SSE2).
 *
 * Plan:
 *   Scratch buffer holds, for cells c = -1 .. n  (that is n+2 cells),
 *   the reconstructed right-face state (7 doubles) and left-face state
 *   (7 doubles) => 14 doubles = 112 bytes per cell.
 *   Buffer size = 112*(n+2) bytes, allocated on the stack (via sub rsp).
 *
 *   Then faces f = 0..n use right-face state of cell f-1 and left-face
 *   state of cell f.
 */

	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function

/* ---- constants ---- */
	.section	.rodata
	.align	8
.LC_one:	.double 1.0
.LC_zero:	.double 0.0
.LC_half:	.double 0.5
.LC_1e99:	.double 1.0e-99
.LC_1e36:	.double 1.0e-36
.LC_0p85:	.double 0.85
.LC_0p10:	.double 0.10
.LC_0p75:	.double 0.75
.LC_0p50:	.double 0.50
.LC_13o12:	.double 1.0833333333333333333333333333333333
.LC_0p25:	.double 0.25
.LC_sixth:	.double 0.16666666666666666666666666666667
.LC_p1:		.double 0.1
.LC_p6:		.double 0.6
.LC_p3:		.double 0.3
.LC_two:	.double 2.0
.LC_seven:	.double 7.0
.LC_eleven:	.double 11.0
.LC_five:	.double 5.0
.LC_three:	.double 3.0
.LC_four:	.double 4.0
	.align	16
.LC_absmask:	.quad 0x7fffffffffffffff
		.quad 0x7fffffffffffffff

	.text

/* Stack frame layout (relative to %rbp):
 *  -8   : flux pointer
 *  -16  : q pointer
 *  -24  : shock pointer
 *  -32  : n
 *  -40  : hybrid
 *  -48  : tiny
 *  -56  : smalldens
 *  -64  : smallpres
 *  -72  : cvisc
 *  -80  : scratch base pointer (recon buffer)
 *  -88  : loop cell index c
 *  -96  : temp
 * -104  : temp
 * -112  : temp
 * -120  : flattening coefficient
 * -128  : temp
 * -136  : temp
 * -144  : temp
 * -152  : temp
 * -160  : temp
 * -168  : temp
 * -176  : temp
 * -184  : temp
 * -192  : temp
 * -200  : temp
 * -208  : temp
 * -216  : temp
 * -224  : temp
 * -232  : temp
 * -240  : temp
 */

ni_faceflux:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$256, %rsp

	/* save args */
	movq	%rdi, -32(%rbp)		/* n */
	movq	%rsi, -16(%rbp)		/* q */
	movq	%rdx, -24(%rbp)		/* shock */
	movq	%rcx, -40(%rbp)		/* hybrid */
	movsd	%xmm0, -48(%rbp)	/* tiny */
	movsd	%xmm1, -56(%rbp)	/* smalldens */
	movsd	%xmm2, -64(%rbp)	/* smallpres */
	movsd	%xmm3, -72(%rbp)	/* cvisc */
	movq	16(%rbp), %rax		/* flux (first stack arg) */
	movq	%rax, -8(%rbp)

	/* allocate recon buffer: 112*(n+2) bytes, 16-byte aligned */
	movq	-32(%rbp), %rax
	addq	$2, %rax
	imulq	$112, %rax, %rax
	addq	$31, %rax
	andq	$-16, %rax
	subq	%rax, %rsp
	andq	$-16, %rsp
	movq	%rsp, -80(%rbp)

/* =====================================================================
 * Steps 1 & 2: flattening + reconstruction, for c = -1 .. n
 * ===================================================================== */
	movq	$-1, -88(%rbp)
.Lrecon_loop:
	movq	-88(%rbp), %rax
	cmpq	-32(%rbp), %rax
	jg	.Lrecon_done

	/* base pointer of cell c in q: q + 56*(c+3) */
	movq	-88(%rbp), %rax
	addq	$3, %rax
	imulq	$56, %rax, %rax
	addq	-16(%rbp), %rax
	movq	%rax, %rbx		/* rbx = &q[cell c] */

	/* ---------------- Step 1: flattening coefficient ---------------- */
	/* d = |p(c+1) - p(c-1)| ; p at offset 32 */
	movsd	56+32(%rbx), %xmm0
	subsd	-56+32(%rbx), %xmm0
	andpd	.LC_absmask(%rip), %xmm0
	movsd	%xmm0, -96(%rbp)	/* d */

	/* den = max(|p(c+2)-p(c-2)|, 1e-99) */
	movsd	112+32(%rbx), %xmm1
	subsd	-112+32(%rbx), %xmm1
	andpd	.LC_absmask(%rip), %xmm1
	movsd	.LC_1e99(%rip), %xmm2
	maxsd	%xmm2, %xmm1
	/* b = d / den */
	movsd	%xmm0, %xmm3
	divsd	%xmm1, %xmm3
	movsd	%xmm3, -104(%rbp)	/* b */

	/* z = d / (gamma(c) * p(c)) ; gamma at 40, p at 32 */
	movsd	40(%rbx), %xmm4
	mulsd	32(%rbx), %xmm4
	movsd	%xmm0, %xmm5
	divsd	%xmm4, %xmm5
	movsd	%xmm5, -112(%rbp)	/* z */

	/* coefficient default 1.0 */
	movsd	.LC_one(%rip), %xmm7
	/* if u(c+1) < u(c) : compute */
	movsd	56+8(%rbx), %xmm0	/* u(c+1) */
	movsd	8(%rbx), %xmm1		/* u(c) */
	comisd	%xmm1, %xmm0		/* flags: xmm0 vs xmm1 */
	jnb	.Lflat_done		/* if !(u(c+1) < u(c)) -> coeff = 1 */

	/* t1 = clamp((0.85 - b)/0.10, 0, 1) */
	movsd	.LC_0p85(%rip), %xmm0
	subsd	-104(%rbp), %xmm0
	divsd	.LC_0p10(%rip), %xmm0
	xorpd	%xmm2, %xmm2
	maxsd	%xmm2, %xmm0
	movsd	.LC_one(%rip), %xmm3
	minsd	%xmm3, %xmm0		/* t1 */

	/* t2 = min((0.75 - z)/0.50, 1) */
	movsd	.LC_0p75(%rip), %xmm1
	subsd	-112(%rbp), %xmm1
	divsd	.LC_0p50(%rip), %xmm1
	minsd	%xmm3, %xmm1		/* t2 */

	/* coeff = min(max(t1,t2), 1) */
	maxsd	%xmm1, %xmm0
	minsd	%xmm3, %xmm0
	movsd	%xmm0, %xmm7
.Lflat_done:
	movsd	%xmm7, -120(%rbp)	/* flattening coefficient */

	/* ---------------- Step 2: reconstruction ---------------- */
	/* destination: scratch + 112*(c+1) */
	movq	-88(%rbp), %rax
	addq	$1, %rax
	imulq	$112, %rax, %rax
	addq	-80(%rbp), %rax
	movq	%rax, %r12		/* r12 = dest: [0..6] right, [7..13] left */

	xorq	%r13, %r13		/* variable index v = 0..6 */
.Lvar_loop:
	/* load s0..s4 = q[c-2..c+2][v] */
	movq	%r13, %rax
	shlq	$3, %rax		/* 8*v */
	leaq	(%rbx,%rax), %r14	/* &q[c][v] */

	movsd	-112(%r14), %xmm8	/* s0 */
	movsd	-56(%r14), %xmm9	/* s1 */
	movsd	(%r14), %xmm10		/* s2 */
	movsd	56(%r14), %xmm11	/* s3 */
	movsd	112(%r14), %xmm12	/* s4 */

	/* ---- b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 ---- */
	movsd	%xmm8, %xmm0
	movsd	%xmm9, %xmm1
	addsd	%xmm1, %xmm1		/* 2 s1 */
	subsd	%xmm1, %xmm0
	addsd	%xmm10, %xmm0		/* s0-2s1+s2 */
	mulsd	%xmm0, %xmm0
	mulsd	.LC_13o12(%rip), %xmm0

	movsd	%xmm8, %xmm1
	movsd	%xmm9, %xmm2
	mulsd	.LC_four(%rip), %xmm2
	subsd	%xmm2, %xmm1
	movsd	%xmm10, %xmm2
	mulsd	.LC_three(%rip), %xmm2
	addsd	%xmm2, %xmm1		/* s0-4s1+3s2 */
	mulsd	%xmm1, %xmm1
	mulsd	.LC_0p25(%rip), %xmm1
	addsd	%xmm1, %xmm0		/* b1 */
	movsd	%xmm0, -128(%rbp)

	/* ---- b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 ---- */
	movsd	%xmm9, %xmm0
	movsd	%xmm10, %xmm1
	addsd	%xmm1, %xmm1
	subsd	%xmm1, %xmm0
	addsd	%xmm11, %xmm0
	mulsd	%xmm0, %xmm0
	mulsd	.LC_13o12(%rip), %xmm0

	movsd	%xmm9, %xmm1
	subsd	%xmm11, %xmm1
	mulsd	%xmm1, %xmm1
	mulsd	.LC_0p25(%rip), %xmm1
	addsd	%xmm1, %xmm0		/* b2 */
	movsd	%xmm0, -136(%rbp)

	/* ---- b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 ---- */
	movsd	%xmm10, %xmm0
	movsd	%xmm11, %xmm1
	addsd	%xmm1, %xmm1
	subsd	%xmm1, %xmm0
	addsd	%xmm12, %xmm0
	mulsd	%xmm0, %xmm0
	mulsd	.LC_13o12(%rip), %xmm0

	movsd	%xmm10, %xmm1
	mulsd	.LC_three(%rip), %xmm1
	movsd	%xmm11, %xmm2
	mulsd	.LC_four(%rip), %xmm2
	subsd	%xmm2, %xmm1
	addsd	%xmm12, %xmm1		/* 3s2-4s3+s4 */
	mulsd	%xmm1, %xmm1
	mulsd	.LC_0p25(%rip), %xmm1
	addsd	%xmm1, %xmm0		/* b3 */
	movsd	%xmm0, -144(%rbp)

	/* tau = |b1 - b3| */
	movsd	-128(%rbp), %xmm0
	subsd	-144(%rbp), %xmm0
	andpd	.LC_absmask(%rip), %xmm0
	movsd	%xmm0, -152(%rbp)	/* tau */

	/* c1 = 1 + tau/(b1+1e-36) */
	movsd	.LC_1e36(%rip), %xmm5
	movsd	-128(%rbp), %xmm1
	addsd	%xmm5, %xmm1
	movsd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2
	addsd	.LC_one(%rip), %xmm2
	movsd	%xmm2, -160(%rbp)	/* c1 */
	/* c2 */
	movsd	-136(%rbp), %xmm1
	addsd	%xmm5, %xmm1
	movsd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2
	addsd	.LC_one(%rip), %xmm2
	movsd	%xmm2, -168(%rbp)	/* c2 */
	/* c3 */
	movsd	-144(%rbp), %xmm1
	addsd	%xmm5, %xmm1
	movsd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2
	addsd	.LC_one(%rip), %xmm2
	movsd	%xmm2, -176(%rbp)	/* c3 */

	/* ---- candidate polynomials ---- */
	/* pr1 = (2 s0 - 7 s1 + 11 s2)/6 */
	movsd	%xmm8, %xmm0
	mulsd	.LC_two(%rip), %xmm0
	movsd	%xmm9, %xmm1
	mulsd	.LC_seven(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movsd	%xmm10, %xmm1
	mulsd	.LC_eleven(%rip), %xmm1
	addsd	%xmm1, %xmm0
	mulsd	.LC_sixth(%rip), %xmm0
	movsd	%xmm0, -184(%rbp)	/* pr1 */

	/* pr2 = (-s1 + 5 s2 + 2 s3)/6 */
	xorpd	%xmm0, %xmm0
	subsd	%xmm9, %xmm0		/* -s1 */
	movsd	%xmm10, %xmm1
	mulsd	.LC_five(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm11, %xmm1
	mulsd	.LC_two(%rip), %xmm1
	addsd	%xmm1, %xmm0
	mulsd	.LC_sixth(%rip), %xmm0
	movsd	%xmm0, -192(%rbp)	/* pr2 */

	/* pr3 = (2 s2 + 5 s3 - s4)/6 */
	movsd	%xmm10, %xmm0
	mulsd	.LC_two(%rip), %xmm0
	movsd	%xmm11, %xmm1
	mulsd	.LC_five(%rip), %xmm1
	addsd	%xmm1, %xmm0
	subsd	%xmm12, %xmm0
	mulsd	.LC_sixth(%rip), %xmm0
	movsd	%xmm0, -200(%rbp)	/* pr3 */

	/* right weights: w1 = 0.1*c1, w2 = 0.6*c2, w3 = 0.3*c3 */
	movsd	-160(%rbp), %xmm0
	mulsd	.LC_p1(%rip), %xmm0	/* w1 */
	movsd	-168(%rbp), %xmm1
	mulsd	.LC_p6(%rip), %xmm1	/* w2 */
	movsd	-176(%rbp), %xmm2
	mulsd	.LC_p3(%rip), %xmm2	/* w3 */
	movsd	%xmm0, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3		/* sum */
	/* right = (w1*pr1 + w2*pr2 + w3*pr3)/sum */
	mulsd	-184(%rbp), %xmm0
	mulsd	-192(%rbp), %xmm1
	mulsd	-200(%rbp), %xmm2
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	divsd	%xmm3, %xmm0
	movsd	%xmm0, -208(%rbp)	/* right (pre-flatten) */

	/* pl1 = (-s0 + 5 s1 + 2 s2)/6 */
	xorpd	%xmm0, %xmm0
	subsd	%xmm8, %xmm0
	movsd	%xmm9, %xmm1
	mulsd	.LC_five(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm10, %xmm1
	mulsd	.LC_two(%rip), %xmm1
	addsd	%xmm1, %xmm0
	mulsd	.LC_sixth(%rip), %xmm0
	movsd	%xmm0, -184(%rbp)	/* pl1 */

	/* pl2 = (2 s1 + 5 s2 - s3)/6 */
	movsd	%xmm9, %xmm0
	mulsd	.LC_two(%rip), %xmm0
	movsd	%xmm10, %xmm1
	mulsd	.LC_five(%rip), %xmm1
	addsd	%xmm1, %xmm0
	subsd	%xmm11, %xmm0
	mulsd	.LC_sixth(%rip), %xmm0
	movsd	%xmm0, -192(%rbp)	/* pl2 */

	/* pl3 = (11 s2 - 7 s3 + 2 s4)/6 */
	movsd	%xmm10, %xmm0
	mulsd	.LC_eleven(%rip), %xmm0
	movsd	%xmm11, %xmm1
	mulsd	.LC_seven(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movsd	%xmm12, %xmm1
	mulsd	.LC_two(%rip), %xmm1
	addsd	%xmm1, %xmm0
	mulsd	.LC_sixth(%rip), %xmm0
	movsd	%xmm0, -200(%rbp)	/* pl3 */

	/* left weights: 0.3*c1, 0.6*c2, 0.1*c3 */
	movsd	-160(%rbp), %xmm0
	mulsd	.LC_p3(%rip), %xmm0
	movsd	-168(%rbp), %xmm1
	mulsd	.LC_p6(%rip), %xmm1
	movsd	-176(%rbp), %xmm2
	mulsd	.LC_p1(%rip), %xmm2
	movsd	%xmm0, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3
	mulsd	-184(%rbp), %xmm0
	mulsd	-192(%rbp), %xmm1
	mulsd	-200(%rbp), %xmm2
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	divsd	%xmm3, %xmm0
	movsd	%xmm0, -216(%rbp)	/* left (pre-flatten) */

	/* mix with cell value: v = coeff*v + (1-coeff)*s2 */
	movsd	-120(%rbp), %xmm4	/* coeff */
	movsd	.LC_one(%rip), %xmm5
	subsd	%xmm4, %xmm5		/* 1-coeff */
	movsd	%xmm5, %xmm6
	mulsd	%xmm10, %xmm6		/* (1-coeff)*s2 */

	movsd	-208(%rbp), %xmm0
	mulsd	%xmm4, %xmm0
	addsd	%xmm6, %xmm0		/* right */
	movsd	-216(%rbp), %xmm1
	mulsd	%xmm4, %xmm1
	addsd	%xmm6, %xmm1		/* left */

	/* monotonicity: if (right - s2)*(s2 - left) <= 0 -> both = s2 */
	movsd	%xmm0, %xmm2
	subsd	%xmm10, %xmm2
	movsd	%xmm10, %xmm3
	subsd	%xmm1, %xmm3
	mulsd	%xmm3, %xmm2
	xorpd	%xmm7, %xmm7
	comisd	%xmm7, %xmm2		/* xmm2 vs 0 */
	ja	.Lmono_ok
	/* includes NaN (unordered -> not above) : set both to s2 */
	movsd	%xmm10, %xmm0
	movsd	%xmm10, %xmm1
.Lmono_ok:
	/* store: right at [v], left at [7+v] */
	movq	%r13, %rax
	shlq	$3, %rax
	movsd	%xmm0, (%r12,%rax)
	movsd	%xmm1, 56(%r12,%rax)

	incq	%r13
	cmpq	$7, %r13
	jl	.Lvar_loop

	/* floors: density >= smalldens, pressure >= smallpres */
	movsd	-56(%rbp), %xmm0	/* smalldens */
	movsd	-64(%rbp), %xmm1	/* smallpres */
	movsd	(%r12), %xmm2
	maxsd	%xmm0, %xmm2
	movsd	%xmm2, (%r12)
	movsd	32(%r12), %xmm2
	maxsd	%xmm1, %xmm2
	movsd	%xmm2, 32(%r12)
	movsd	56(%r12), %xmm2
	maxsd	%xmm0, %xmm2
	movsd	%xmm2, 56(%r12)
	movsd	88(%r12), %xmm2
	maxsd	%xmm1, %xmm2
	movsd	%xmm2, 88(%r12)

	incq	-88(%rbp)
	jmp	.Lrecon_loop
.Lrecon_done:

/* =====================================================================
 * Steps 3 & 4: Riemann solver + viscosity, for faces f = 0 .. n
 * =====================================================================
 * Frame slots used in this phase (relative to rbp):
 *  -232 : face index f
 *  left state  (7 doubles)  at -320 .. -264
 *  right state (7 doubles)  at -376 .. -320
 *  conserved L (5)          at -416
 *  conserved R (5)          at -456
 *  flux L      (5)          at -496
 *  flux R      (5)          at -536
 *  SL                       at -544
 *  SR                       at -552
 *  misc                     at -560 ... -640
 */
	subq	$512, %rsp
	movq	$0, -232(%rbp)
.Lface_loop:
	movq	-232(%rbp), %rax
	cmpq	-32(%rbp), %rax
	jg	.Lface_done

	/* left state = right-face state of cell f-1 -> scratch + 112*f + 0 */
	movq	-232(%rbp), %rax
	imulq	$112, %rax, %rcx
	addq	-80(%rbp), %rcx
	movq	%rcx, %r14		/* &left state (7 doubles) */
	/* right state = left-face state of cell f -> scratch + 112*(f+1) + 56 */
	movq	-232(%rbp), %rax
	addq	$1, %rax
	imulq	$112, %rax, %rcx
	addq	-80(%rbp), %rcx
	addq	$56, %rcx
	movq	%rcx, %r15		/* &right state (7 doubles) */

	/* flux output pointer: flux + 40*f */
	movq	-232(%rbp), %rax
	imulq	$40, %rax, %rax
	addq	-8(%rbp), %rax
	movq	%rax, %rbx		/* rbx = &flux[5*f] */

	/* --- check tiny: min(rhoL,rhoR,pL,pR) < tiny -> zero flux --- */
	movsd	(%r14), %xmm0		/* rhoL */
	movsd	(%r15), %xmm1
	minsd	%xmm1, %xmm0
	movsd	32(%r14), %xmm1
	minsd	%xmm1, %xmm0
	movsd	32(%r15), %xmm1
	minsd	%xmm1, %xmm0
	movsd	-48(%rbp), %xmm1	/* tiny */
	comisd	%xmm1, %xmm0		/* xmm0 vs tiny */
	jae	.Lriemann

	/* zero the five flux components */
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, 0(%rbx)
	movsd	%xmm0, 8(%rbx)
	movsd	%xmm0, 16(%rbx)
	movsd	%xmm0, 24(%rbx)
	movsd	%xmm0, 32(%rbx)
	jmp	.Lviscosity

.Lriemann:
	/* ---- build conserved + physical flux for left state ---- */
	/* layout per state: 0 rho, 8 u, 16 v, 24 w, 32 p, 40 gamma, 48 eint */
	movq	%r14, %r13
	leaq	-416(%rbp), %r12	/* consL */
	leaq	-496(%rbp), %rax
	movq	%rax, -560(%rbp)	/* fluxL ptr */
	call_build_L:
	/* inline build for L */
	movsd	0(%r13), %xmm0		/* rho */
	movsd	8(%r13), %xmm1		/* u */
	movsd	16(%r13), %xmm2		/* v */
	movsd	24(%r13), %xmm3		/* w */
	movsd	32(%r13), %xmm4		/* p */
	movsd	48(%r13), %xmm5		/* eint */

	movsd	%xmm0, 0(%r12)		/* c0 = rho */
	movsd	%xmm0, %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, 8(%r12)		/* c1 = rho u */
	movsd	%xmm0, %xmm7
	mulsd	%xmm2, %xmm7
	movsd	%xmm7, 16(%r12)		/* c2 = rho v */
	movsd	%xmm0, %xmm8
	mulsd	%xmm3, %xmm8
	movsd	%xmm8, 24(%r12)		/* c3 = rho w */
	/* c4 = 0.5*rho*(u^2+v^2+w^2) + eint */
	movsd	%xmm1, %xmm9
	mulsd	%xmm9, %xmm9
	movsd	%xmm2, %xmm10
	mulsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm9
	movsd	%xmm3, %xmm10
	mulsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm9
	mulsd	%xmm0, %xmm9
	mulsd	.LC_half(%rip), %xmm9
	addsd	%xmm5, %xmm9
	movsd	%xmm9, 32(%r12)		/* c4 = E */

	/* physical flux */
	movq	-560(%rbp), %rax
	movsd	0(%r12), %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, 0(%rax)		/* rho u */
	movsd	8(%r12), %xmm10
	mulsd	%xmm1, %xmm10
	addsd	%xmm4, %xmm10
	movsd	%xmm10, 8(%rax)		/* rho u^2 + p */
	movsd	16(%r12), %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, 16(%rax)
	movsd	24(%r12), %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, 24(%rax)
	movsd	%xmm9, %xmm10
	addsd	%xmm4, %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, 32(%rax)	/* (E+p) u */

	/* sound speed cL = sqrt(gamma*p/rho) */
	movsd	40(%r13), %xmm11
	mulsd	%xmm4, %xmm11
	divsd	%xmm0, %xmm11
	sqrtsd	%xmm11, %xmm11
	movsd	%xmm11, -568(%rbp)	/* cL */
	movsd	%xmm1, -576(%rbp)	/* uL */
	movsd	%xmm0, -584(%rbp)	/* rhoL */
	movsd	%xmm4, -592(%rbp)	/* pL */
	movsd	%xmm9, -600(%rbp)	/* EL */

	/* ---- build conserved + physical flux for right state ---- */
	movq	%r15, %r13
	leaq	-456(%rbp), %r12	/* consR */
	leaq	-536(%rbp), %rax
	movq	%rax, -560(%rbp)	/* fluxR ptr */

	movsd	0(%r13), %xmm0
	movsd	8(%r13), %xmm1
	movsd	16(%r13), %xmm2
	movsd	24(%r13), %xmm3
	movsd	32(%r13), %xmm4
	movsd	48(%r13), %xmm5

	movsd	%xmm0, 0(%r12)
	movsd	%xmm0, %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, 8(%r12)
	movsd	%xmm0, %xmm7
	mulsd	%xmm2, %xmm7
	movsd	%xmm7, 16(%r12)
	movsd	%xmm0, %xmm8
	mulsd	%xmm3, %xmm8
	movsd	%xmm8, 24(%r12)
	movsd	%xmm1, %xmm9
	mulsd	%xmm9, %xmm9
	movsd	%xmm2, %xmm10
	mulsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm9
	movsd	%xmm3, %xmm10
	mulsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm9
	mulsd	%xmm0, %xmm9
	mulsd	.LC_half(%rip), %xmm9
	addsd	%xmm5, %xmm9
	movsd	%xmm9, 32(%r12)

	movq	-560(%rbp), %rax
	movsd	0(%r12), %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, 0(%rax)
	movsd	8(%r12), %xmm10
	mulsd	%xmm1, %xmm10
	addsd	%xmm4, %xmm10
	movsd	%xmm10, 8(%rax)
	movsd	16(%r12), %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, 16(%rax)
	movsd	24(%r12), %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, 24(%rax)
	movsd	%xmm9, %xmm10
	addsd	%xmm4, %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, 32(%rax)

	movsd	40(%r13), %xmm11
	mulsd	%xmm4, %xmm11
	divsd	%xmm0, %xmm11
	sqrtsd	%xmm11, %xmm11
	movsd	%xmm11, -608(%rbp)	/* cR */
	movsd	%xmm1, -616(%rbp)	/* uR */
	movsd	%xmm0, -624(%rbp)	/* rhoR */
	movsd	%xmm4, -632(%rbp)	/* pR */
	movsd	%xmm9, -640(%rbp)	/* ER */

	/* ---- wave speeds (Davis) ---- */
	/* SL = min(uL - cL, uR - cR) */
	movsd	-576(%rbp), %xmm0
	subsd	-568(%rbp), %xmm0
	movsd	-616(%rbp), %xmm1
	subsd	-608(%rbp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, -544(%rbp)	/* SL */
	/* SR = max(uL + cL, uR + cR) */
	movsd	-576(%rbp), %xmm0
	addsd	-568(%rbp), %xmm0
	movsd	-616(%rbp), %xmm1
	addsd	-608(%rbp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, -552(%rbp)	/* SR */

	/* ---- choose solver branch ---- */
	cmpq	$0, -40(%rbp)
	je	.Lhllc_path
	/* hybrid: check shock[f-1+1] = shock[f] and shock[f+1] */
	movq	-24(%rbp), %rax
	movq	-232(%rbp), %rcx
	movq	(%rax,%rcx,8), %r8	/* shock index f -> cell f-1 */
	movq	8(%rax,%rcx,8), %r9	/* shock index f+1 -> cell f */
	orq	%r9, %r8
	jnz	.Lhll_path

.Lhllc_path:
	/* --- HLLC --- */
	/* if SL >= 0 : flux = fluxL */
	movsd	-544(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	jb	.Lhllc_not_left
	leaq	-496(%rbp), %rsi
	jmp	.Lcopy_flux
.Lhllc_not_left:
	/* if SR < 0 : flux = fluxR */
	movsd	-552(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	jae	.Lhllc_star
	leaq	-536(%rbp), %rsi
	jmp	.Lcopy_flux

.Lhllc_star:
	/* mL = rhoL*(SL - uL) ; mR = rhoR*(SR - uR) */
	movsd	-544(%rbp), %xmm0
	subsd	-576(%rbp), %xmm0
	mulsd	-584(%rbp), %xmm0	/* mL */
	movsd	%xmm0, -648(%rbp)
	movsd	-552(%rbp), %xmm1
	subsd	-616(%rbp), %xmm1
	mulsd	-624(%rbp), %xmm1	/* mR */
	movsd	%xmm1, -656(%rbp)

	/* qs = (mR*uR - mL*uL + pL - pR) / (mR - mL) */
	movsd	%xmm1, %xmm2
	mulsd	-616(%rbp), %xmm2	/* mR uR */
	movsd	%xmm0, %xmm3
	mulsd	-576(%rbp), %xmm3	/* mL uL */
	subsd	%xmm3, %xmm2
	addsd	-592(%rbp), %xmm2
	subsd	-632(%rbp), %xmm2
	movsd	%xmm1, %xmm4
	subsd	%xmm0, %xmm4		/* mR - mL */
	divsd	%xmm4, %xmm2
	movsd	%xmm2, -664(%rbp)	/* qs */

	/* ps = mL*(qs - uL) + pL */
	movsd	%xmm2, %xmm5
	subsd	-576(%rbp), %xmm5
	mulsd	%xmm0, %xmm5
	addsd	-592(%rbp), %xmm5
	movsd	%xmm5, -672(%rbp)	/* ps */

	/* choose side */
	xorpd	%xmm6, %xmm6
	comisd	%xmm6, %xmm2		/* qs vs 0 */
	jb	.Lhllc_right_side

	/* left side: S = SL, state = L */
	movsd	-544(%rbp), %xmm7	/* S */
	movq	%r14, %r13		/* state ptr */
	leaq	-416(%rbp), %r12	/* cons */
	leaq	-496(%rbp), %r9		/* phys flux */
	movsd	-576(%rbp), %xmm8	/* u */
	movsd	-584(%rbp), %xmm9	/* rho */
	movsd	-592(%rbp), %xmm10	/* p */
	movsd	-600(%rbp), %xmm11	/* E */
	jmp	.Lhllc_assemble
.Lhllc_right_side:
	movsd	-552(%rbp), %xmm7
	movq	%r15, %r13
	leaq	-456(%rbp), %r12
	leaq	-536(%rbp), %r9
	movsd	-616(%rbp), %xmm8
	movsd	-624(%rbp), %xmm9
	movsd	-632(%rbp), %xmm10
	movsd	-640(%rbp), %xmm11

.Lhllc_assemble:
	/* k = S - u ; d = S - qs ; r = k/d */
	movsd	%xmm7, %xmm0
	subsd	%xmm8, %xmm0		/* k */
	movsd	%xmm7, %xmm1
	subsd	-664(%rbp), %xmm1	/* d */
	movsd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2		/* r = k/d */

	/* star0 = rho*r */
	movsd	%xmm9, %xmm3
	mulsd	%xmm2, %xmm3		/* rho r */
	movsd	%xmm3, -680(%rbp)	/* star0 */
	/* star1 = rho*r*qs */
	movsd	%xmm3, %xmm4
	mulsd	-664(%rbp), %xmm4
	movsd	%xmm4, -688(%rbp)
	/* star2 = rho*v*r */
	movsd	16(%r13), %xmm4
	mulsd	%xmm9, %xmm4
	mulsd	%xmm2, %xmm4
	movsd	%xmm4, -696(%rbp)
	/* star3 = rho*w*r */
	movsd	24(%r13), %xmm4
	mulsd	%xmm9, %xmm4
	mulsd	%xmm2, %xmm4
	movsd	%xmm4, -704(%rbp)
	/* star4 = (E*k + ps*qs - p*u)/d */
	movsd	%xmm11, %xmm4
	mulsd	%xmm0, %xmm4		/* E k */
	movsd	-672(%rbp), %xmm5
	mulsd	-664(%rbp), %xmm5	/* ps qs */
	addsd	%xmm5, %xmm4
	movsd	%xmm10, %xmm5
	mulsd	%xmm8, %xmm5		/* p u */
	subsd	%xmm5, %xmm4
	divsd	%xmm1, %xmm4
	movsd	%xmm4, -712(%rbp)

	/* flux = physflux + S*(star - cons) */
	leaq	-680(%rbp), %r10	/* star array (star0..star4 descending) */
	/* star stored at -680,-688,-696,-704,-712 => stride -8.
	   Handle explicitly. */
	movsd	-680(%rbp), %xmm0
	subsd	0(%r12), %xmm0
	mulsd	%xmm7, %xmm0
	addsd	0(%r9), %xmm0
	movsd	%xmm0, 0(%rbx)

	movsd	-688(%rbp), %xmm0
	subsd	8(%r12), %xmm0
	mulsd	%xmm7, %xmm0
	addsd	8(%r9), %xmm0
	movsd	%xmm0, 8(%rbx)

	movsd	-696(%rbp), %xmm0
	subsd	16(%r12), %xmm0
	mulsd	%xmm7, %xmm0
	addsd	16(%r9), %xmm0
	movsd	%xmm0, 16(%rbx)

	movsd	-704(%rbp), %xmm0
	subsd	24(%r12), %xmm0
	mulsd	%xmm7, %xmm0
	addsd	24(%r9), %xmm0
	movsd	%xmm0, 24(%rbx)

	movsd	-712(%rbp), %xmm0
	subsd	32(%r12), %xmm0
	mulsd	%xmm7, %xmm0
	addsd	32(%r9), %xmm0
	movsd	%xmm0, 32(%rbx)
	jmp	.Lviscosity

.Lhll_path:
	/* --- HLL (shock-detected hybrid) --- */
	/* if SL > 0 : fluxL */
	movsd	-544(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	jbe	.Lhll_not_left
	leaq	-496(%rbp), %rsi
	jmp	.Lcopy_flux
.Lhll_not_left:
	/* if SR < 0 : fluxR */
	movsd	-552(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	jae	.Lhll_mid
	leaq	-536(%rbp), %rsi
	jmp	.Lcopy_flux
.Lhll_mid:
	/* (SR*FL - SL*FR + SR*SL*(UR - UL)) / (SR - SL) */
	movsd	-552(%rbp), %xmm6	/* SR */
	movsd	-544(%rbp), %xmm7	/* SL */
	movsd	%xmm6, %xmm8
	mulsd	%xmm7, %xmm8		/* SR*SL */
	movsd	%xmm6, %xmm9
	subsd	%xmm7, %xmm9		/* SR - SL */

	xorq	%rax, %rax
.Lhll_mid_loop:
	movsd	-496(%rbp,%rax), %xmm0	/* FL[i] */
	mulsd	%xmm6, %xmm0
	movsd	-536(%rbp,%rax), %xmm1	/* FR[i] */
	mulsd	%xmm7, %xmm1
	subsd	%xmm1, %xmm0
	movsd	-456(%rbp,%rax), %xmm2	/* UR[i] */
	subsd	-416(%rbp,%rax), %xmm2	/* - UL[i] */
	mulsd	%xmm8, %xmm2
	addsd	%xmm2, %xmm0
	divsd	%xmm9, %xmm0
	movsd	%xmm0, (%rbx,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jl	.Lhll_mid_loop
	jmp	.Lviscosity

.Lcopy_flux:
	/* copy 5 doubles from %rsi to %rbx */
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

/* ---------------- Step 4: artificial viscosity ---------------- */
.Lviscosity:
	movsd	-72(%rbp), %xmm15	/* cvisc */
	xorpd	%xmm14, %xmm14
	ucomisd	%xmm14, %xmm15
	jp	.Lvisc_do
	je	.Lface_next
.Lvisc_do:
	/* cell A = f-1 : q + 56*((f-1)+3) = q + 56*(f+2) */
	movq	-232(%rbp), %rax
	addq	$2, %rax
	imulq	$56, %rax, %rcx
	addq	-16(%rbp), %rcx
	movq	%rcx, %r12		/* &A */
	leaq	56(%rcx), %r13		/* &B (cell f) */

	/* nu = cvisc * max(uA - uB, 0) */
	movsd	8(%r12), %xmm0
	subsd	8(%r13), %xmm0
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0
	mulsd	%xmm15, %xmm0
	movsd	%xmm0, %xmm13		/* nu */

	/* conserved A */
	movsd	0(%r12), %xmm1		/* rhoA */
	movsd	8(%r12), %xmm2		/* uA */
	movsd	16(%r12), %xmm3
	movsd	24(%r12), %xmm4
	movsd	48(%r12), %xmm5		/* eint */
	/* conserved B */
	movsd	0(%r13), %xmm6
	movsd	8(%r13), %xmm7
	movsd	16(%r13), %xmm8
	movsd	24(%r13), %xmm9
	movsd	48(%r13), %xmm10

	/* comp 0: rhoA - rhoB */
	movsd	%xmm1, %xmm11
	subsd	%xmm6, %xmm11
	mulsd	%xmm13, %xmm11
	addsd	0(%rbx), %xmm11
	movsd	%xmm11, 0(%rbx)

	/* comp 1: rhoA uA - rhoB uB */
	movsd	%xmm1, %xmm11
	mulsd	%xmm2, %xmm11
	movsd	%xmm6, %xmm12
	mulsd	%xmm7, %xmm12
	subsd	%xmm12, %xmm11
	mulsd	%xmm13, %xmm11
	addsd	8(%rbx), %xmm11
	movsd	%xmm11, 8(%rbx)

	/* comp 2 */
	movsd	%xmm1, %xmm11
	mulsd	%xmm3, %xmm11
	movsd	%xmm6, %xmm12
	mulsd	%xmm8, %xmm12
	subsd	%xmm12, %xmm11
	mulsd	%xmm13, %xmm11
	addsd	16(%rbx), %xmm11
	movsd	%xmm11, 16(%rbx)

	/* comp 3 */
	movsd	%xmm1, %xmm11
	mulsd	%xmm4, %xmm11
	movsd	%xmm6, %xmm12
	mulsd	%xmm9, %xmm12
	subsd	%xmm12, %xmm11
	mulsd	%xmm13, %xmm11
	addsd	24(%rbx), %xmm11
	movsd	%xmm11, 24(%rbx)

	/* comp 4: EA - EB */
	movsd	%xmm2, %xmm11
	mulsd	%xmm11, %xmm11
	movsd	%xmm3, %xmm12
	mulsd	%xmm12, %xmm12
	addsd	%xmm12, %xmm11
	movsd	%xmm4, %xmm12
	mulsd	%xmm12, %xmm12
	addsd	%xmm12, %xmm11
	mulsd	%xmm1, %xmm11
	mulsd	.LC_half(%rip), %xmm11
	addsd	%xmm5, %xmm11		/* EA */

	movsd	%xmm7, %xmm12
	mulsd	%xmm12, %xmm12
	movsd	%xmm8, %xmm0
	mulsd	%xmm0, %xmm0
	addsd	%xmm0, %xmm12
	movsd	%xmm9, %xmm0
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
	incq	-232(%rbp)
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

	.size	ni_faceflux, .-ni_faceflux
	.section	.note.GNU-stack,"",@progbits
