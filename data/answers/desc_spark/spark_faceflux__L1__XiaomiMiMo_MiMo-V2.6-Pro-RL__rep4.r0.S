/*
 * spark_faceflux: face fluxes from primitive states (WENO5 + HLLC + flattening
 * + linear artificial viscosity).
 *
 * stack frame (rsp relative):
 *   0    .. 127   state block of one cell  (left[7], flat, right[7])
 *   128  .. 255   state block of another cell
 *   256  .. 327   U_L[5], F_L[5]
 *   336  .. 407   U_R[5], F_R[5]
 *   416,424       SL, SR
 *   432,440       qs, ps
 *   448           d
 *   456,464       cL, cR
 *   472           hybrid
 *   480..496      c1, c2, c3
 *   504..536      tiny, smalldens, smallpres, cvisc
 */

	.text
	.globl	spark_faceflux
	.type	spark_faceflux, @function
spark_faceflux:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$0x218, %rsp

	movsd	%xmm0, 504(%rsp)		/* tiny      */
	movsd	%xmm1, 512(%rsp)		/* smalldens */
	movsd	%xmm2, 520(%rsp)		/* smallpres */
	movsd	%xmm3, 528(%rsp)		/* cvisc     */
	movq	%rcx, 472(%rsp)			/* hybrid    */

	leaq	168(%rsi), %rbx			/* q of cell -1 */
	leaq	0(%rsp), %r12			/* block for cell c-1 */
	leaq	128(%rsp), %r13			/* block for cell c   */
	leaq	-40(%r8), %rbp			/* &flux[5*f]  */
	leaq	-8(%rdx), %r15			/* &shock[f]   */
	leaq	2(%rdi), %r14			/* n+2 passes  */
	xorl	%r11d, %r11d			/* first pass flag */

.Lloop:
	/* ===================== 1. flattening ===================== */
	movsd	.LC_one(%rip), %xmm15		/* m = 1 */
	leaq	-56(%rbx), %rax			/* j = c-1 */
	movl	$3, %ecx
.Ljloop:
	movsd	32(%rax), %xmm0			/* p[j]    */
	movsd	88(%rax), %xmm1			/* p[j+1]  */
	subsd	-24(%rax), %xmm1		/* p[j+1]-p[j-1] */
	andpd	.LC_abs(%rip), %xmm1		/* d1 */
	movsd	144(%rax), %xmm2		/* p[j+2]  */
	subsd	-80(%rax), %xmm2		/* p[j+2]-p[j-2] */
	andpd	.LC_abs(%rip), %xmm2		/* d2 */
	movsd	.LC_1e99(%rip), %xmm3
	maxsd	%xmm3, %xmm2			/* max(d2,1e-99) */
	movapd	%xmm1, %xmm3
	divsd	%xmm2, %xmm3			/* beta */
	movsd	40(%rax), %xmm4			/* gamma[j] */
	mulsd	32(%rax), %xmm4			/* gamma[j]*p[j] */
	movapd	%xmm1, %xmm5
	divsd	%xmm4, %xmm5			/* z */
	movsd	.LC_085(%rip), %xmm6
	subsd	%xmm3, %xmm6
	divsd	.LC_01(%rip), %xmm6		/* (0.85-beta)/0.1 */
	movsd	.LC_one(%rip), %xmm8
	minsd	%xmm8, %xmm6
	xorpd	%xmm7, %xmm7
	maxsd	%xmm7, %xmm6			/* g */
	movsd	-48(%rax), %xmm3		/* u[j-1] */
	ucomisd	64(%rax), %xmm3			/* compare u[j-1] ? u[j+1] */
	jbe	.Ljcont				/* not (u[j+1] < u[j-1]) */
	movsd	.LC_075(%rip), %xmm3
	subsd	%xmm5, %xmm3
	divsd	.LC_05(%rip), %xmm3		/* (0.75-z)/0.5 */
	minsd	%xmm8, %xmm3
	maxsd	%xmm3, %xmm6			/* g = max(g,t) */
	minsd	%xmm6, %xmm15			/* m = min(m,g) */
.Ljcont:
	addq	$56, %rax
	decl	%ecx
	jnz	.Ljloop
	movsd	%xmm15, 56(%r13)		/* flat[c] */

	/* ================= 2. WENO face states =================== */
	leaq	-112(%rbx), %rsi		/* &s0 */
	movq	%r13, %rdi			/* &left[k] */
	movl	$7, %ecx
.Lkloop:
	movsd	0(%rsi), %xmm0			/* s0 */
	movsd	56(%rsi), %xmm1			/* s1 */
	movsd	112(%rsi), %xmm2		/* s2 */
	movsd	168(%rsi), %xmm3		/* s3 */
	movsd	224(%rsi), %xmm4		/* s4 */

	/* d1 = s0-2*s1+s2 ; d2 = s0-4*s1+3*s2 */
	movapd	%xmm1, %xmm5
	addsd	%xmm1, %xmm5			/* 2*s1 */
	movapd	%xmm0, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm2, %xmm6			/* d1 */
	movapd	%xmm5, %xmm7
	addsd	%xmm5, %xmm7			/* 4*s1 */
	movapd	%xmm2, %xmm9
	addsd	%xmm2, %xmm9			/* 2*s2 */
	movapd	%xmm9, %xmm10
	addsd	%xmm2, %xmm10			/* 3*s2 */
	movapd	%xmm0, %xmm8
	subsd	%xmm7, %xmm8
	addsd	%xmm10, %xmm8			/* d2 */
	mulsd	%xmm6, %xmm6
	mulsd	.LC_1312(%rip), %xmm6
	mulsd	%xmm8, %xmm8
	mulsd	.LC_025(%rip), %xmm8
	addsd	%xmm8, %xmm6			/* b1 */

	/* d3 = s1-2*s2+s3 ; d4 = s1-s3 */
	movapd	%xmm1, %xmm5
	subsd	%xmm9, %xmm5
	addsd	%xmm3, %xmm5			/* d3 */
	movapd	%xmm1, %xmm7
	subsd	%xmm3, %xmm7			/* d4 */
	mulsd	%xmm5, %xmm5
	mulsd	.LC_1312(%rip), %xmm5
	mulsd	%xmm7, %xmm7
	mulsd	.LC_025(%rip), %xmm7
	addsd	%xmm7, %xmm5			/* b2 */

	/* d5 = s2-2*s3+s4 ; d6 = 3*s2-4*s3+s4 */
	movapd	%xmm3, %xmm7
	addsd	%xmm3, %xmm7			/* 2*s3 */
	movapd	%xmm2, %xmm8
	subsd	%xmm7, %xmm8
	addsd	%xmm4, %xmm8			/* d5 */
	movapd	%xmm7, %xmm11
	addsd	%xmm3, %xmm11			/* 4*s3 */
	movapd	%xmm10, %xmm12			/* 3*s2 */
	subsd	%xmm11, %xmm12
	addsd	%xmm4, %xmm12			/* d6 */
	mulsd	%xmm8, %xmm8
	mulsd	.LC_1312(%rip), %xmm8
	mulsd	%xmm12, %xmm12
	mulsd	.LC_025(%rip), %xmm12
	addsd	%xmm12, %xmm8			/* b3 */

	/* tau = |b1-b3| , ck = 1 + tau/(bk+1e-36) */
	movapd	%xmm6, %xmm9
	subsd	%xmm8, %xmm9
	andpd	.LC_abs(%rip), %xmm9		/* tau */
	movsd	.LC_1e36(%rip), %xmm10
	addsd	%xmm6, %xmm10
	movapd	%xmm9, %xmm11
	divsd	%xmm10, %xmm11
	addsd	.LC_one(%rip), %xmm11
	movsd	%xmm11, 480(%rsp)		/* c1 */
	movsd	.LC_1e36(%rip), %xmm10
	addsd	%xmm5, %xmm10
	movapd	%xmm9, %xmm11
	divsd	%xmm10, %xmm11
	addsd	.LC_one(%rip), %xmm11
	movsd	%xmm11, 488(%rsp)		/* c2 */
	movsd	.LC_1e36(%rip), %xmm10
	addsd	%xmm8, %xmm10
	movapd	%xmm9, %xmm11
	divsd	%xmm10, %xmm11
	addsd	.LC_one(%rip), %xmm11
	movsd	%xmm11, 496(%rsp)		/* c3 */

	/* ---- right state ---- */
	movsd	480(%rsp), %xmm5
	mulsd	.LC_01(%rip), %xmm5		/* a1 */
	movsd	488(%rsp), %xmm6
	mulsd	.LC_06(%rip), %xmm6		/* a2 */
	movsd	496(%rsp), %xmm7
	mulsd	.LC_03(%rip), %xmm7		/* a3 */
	movapd	%xmm5, %xmm8
	addsd	%xmm6, %xmm8
	addsd	%xmm7, %xmm8			/* sum */
	divsd	%xmm8, %xmm5
	divsd	%xmm8, %xmm6
	divsd	%xmm8, %xmm7			/* w1,w2,w3 */
	/* X1 = 2*s0 - 7*s1 + 11*s2 */
	movapd	%xmm0, %xmm8
	addsd	%xmm0, %xmm8
	movapd	%xmm1, %xmm9
	mulsd	.LC_7(%rip), %xmm9
	subsd	%xmm9, %xmm8
	movapd	%xmm2, %xmm9
	mulsd	.LC_11(%rip), %xmm9
	addsd	%xmm9, %xmm8
	/* X2 = -s1 + 5*s2 + 2*s3 */
	xorpd	%xmm9, %xmm9
	subsd	%xmm1, %xmm9
	movapd	%xmm2, %xmm10
	mulsd	.LC_5(%rip), %xmm10
	addsd	%xmm10, %xmm9
	movapd	%xmm3, %xmm10
	addsd	%xmm3, %xmm10
	addsd	%xmm10, %xmm9
	/* X3 = 2*s2 + 5*s3 - s4 */
	movapd	%xmm2, %xmm10
	addsd	%xmm2, %xmm10
	movapd	%xmm3, %xmm11
	mulsd	.LC_5(%rip), %xmm11
	addsd	%xmm11, %xmm10
	subsd	%xmm4, %xmm10
	/* r */
	mulsd	%xmm5, %xmm8
	divsd	.LC_6(%rip), %xmm8
	mulsd	%xmm6, %xmm9
	divsd	.LC_6(%rip), %xmm9
	addsd	%xmm9, %xmm8
	mulsd	%xmm7, %xmm10
	divsd	.LC_6(%rip), %xmm10
	addsd	%xmm10, %xmm8
	movsd	56(%r13), %xmm9			/* flat[c] */
	movsd	.LC_one(%rip), %xmm10
	subsd	%xmm9, %xmm10
	mulsd	%xmm2, %xmm10			/* (1-flat)*s2 */
	mulsd	%xmm9, %xmm8			/* flat*r */
	addsd	%xmm10, %xmm8			/* r */
	movapd	%xmm8, %xmm15			/* keep r */

	/* ---- left state ---- */
	movsd	480(%rsp), %xmm5
	mulsd	.LC_03(%rip), %xmm5
	movsd	488(%rsp), %xmm6
	mulsd	.LC_06(%rip), %xmm6
	movsd	496(%rsp), %xmm7
	mulsd	.LC_01(%rip), %xmm7
	movapd	%xmm5, %xmm8
	addsd	%xmm6, %xmm8
	addsd	%xmm7, %xmm8
	divsd	%xmm8, %xmm5
	divsd	%xmm8, %xmm6
	divsd	%xmm8, %xmm7
	/* X1' = -s0 + 5*s1 + 2*s2 */
	xorpd	%xmm8, %xmm8
	subsd	%xmm0, %xmm8
	movapd	%xmm1, %xmm9
	mulsd	.LC_5(%rip), %xmm9
	addsd	%xmm9, %xmm8
	movapd	%xmm2, %xmm9
	addsd	%xmm2, %xmm9
	addsd	%xmm9, %xmm8
	/* X2' = 2*s1 + 5*s2 - s3 */
	movapd	%xmm1, %xmm9
	addsd	%xmm1, %xmm9
	movapd	%xmm2, %xmm10
	mulsd	.LC_5(%rip), %xmm10
	addsd	%xmm10, %xmm9
	subsd	%xmm3, %xmm9
	/* X3' = 11*s2 - 7*s3 + 2*s4 */
	movapd	%xmm2, %xmm10
	mulsd	.LC_11(%rip), %xmm10
	movapd	%xmm3, %xmm11
	mulsd	.LC_7(%rip), %xmm11
	subsd	%xmm11, %xmm10
	movapd	%xmm4, %xmm11
	addsd	%xmm4, %xmm11
	addsd	%xmm11, %xmm10
	/* l */
	mulsd	%xmm5, %xmm8
	divsd	.LC_6(%rip), %xmm8
	mulsd	%xmm6, %xmm9
	divsd	.LC_6(%rip), %xmm9
	addsd	%xmm9, %xmm8
	mulsd	%xmm7, %xmm10
	divsd	.LC_6(%rip), %xmm10
	addsd	%xmm10, %xmm8
	movsd	56(%r13), %xmm9
	movsd	.LC_one(%rip), %xmm10
	subsd	%xmm9, %xmm10
	mulsd	%xmm2, %xmm10
	mulsd	%xmm9, %xmm8
	addsd	%xmm10, %xmm8			/* l */

	/* monotonicity check */
	movapd	%xmm15, %xmm9
	subsd	%xmm2, %xmm9			/* r - s2 */
	movapd	%xmm2, %xmm10
	subsd	%xmm8, %xmm10			/* s2 - l */
	mulsd	%xmm10, %xmm9
	xorpd	%xmm11, %xmm11
	ucomisd	%xmm11, %xmm9
	jbe	.Lkforced
	movsd	%xmm8, (%rdi)
	movsd	%xmm15, 64(%rdi)
	jmp	.Lknext
.Lkforced:
	movsd	%xmm2, (%rdi)
	movsd	%xmm2, 64(%rdi)
.Lknext:
	addq	$8, %rsi
	addq	$8, %rdi
	decl	%ecx
	jnz	.Lkloop

	/* floor rho and p */
	movsd	0(%r13), %xmm0
	maxsd	512(%rsp), %xmm0
	movsd	%xmm0, 0(%r13)
	movsd	32(%r13), %xmm0
	maxsd	520(%rsp), %xmm0
	movsd	%xmm0, 32(%r13)
	movsd	64(%r13), %xmm0
	maxsd	512(%rsp), %xmm0
	movsd	%xmm0, 64(%r13)
	movsd	96(%r13), %xmm0
	maxsd	520(%rsp), %xmm0
	movsd	%xmm0, 96(%r13)

	testl	%r11d, %r11d
	jz	.Lskip_flux

	/* ================= 3. Riemann flux ======================= */
	/* guard: any of rho_L, rho_R, p_L, p_R in (0,tiny) */
	movsd	64(%r12), %xmm0
	ucomisd	504(%rsp), %xmm0
	jb	.Lzero_flux
	movsd	0(%r13), %xmm0
	ucomisd	504(%rsp), %xmm0
	jb	.Lzero_flux
	movsd	96(%r12), %xmm0
	ucomisd	504(%rsp), %xmm0
	jb	.Lzero_flux
	movsd	32(%r13), %xmm0
	ucomisd	504(%rsp), %xmm0
	jb	.Lzero_flux

	/* U_L, F_L */
	movsd	72(%r12), %xmm0
	mulsd	%xmm0, %xmm0
	movsd	80(%r12), %xmm1
	mulsd	%xmm1, %xmm1
	movsd	88(%r12), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	movsd	64(%r12), %xmm3
	mulsd	.LC_05(%rip), %xmm3
	mulsd	%xmm0, %xmm3
	addsd	112(%r12), %xmm3		/* E_L */
	movsd	%xmm3, 288(%rsp)
	movsd	64(%r12), %xmm0
	movsd	%xmm0, 256(%rsp)
	mulsd	72(%r12), %xmm0
	movsd	%xmm0, 264(%rsp)		/* rho*u */
	movsd	64(%r12), %xmm1
	mulsd	80(%r12), %xmm1
	movsd	%xmm1, 272(%rsp)
	movsd	64(%r12), %xmm2
	mulsd	88(%r12), %xmm2
	movsd	%xmm2, 280(%rsp)
	movsd	%xmm0, 296(%rsp)		/* F_L[0] */
	mulsd	72(%r12), %xmm0
	addsd	96(%r12), %xmm0
	movsd	%xmm0, 304(%rsp)
	movsd	264(%rsp), %xmm0
	mulsd	80(%r12), %xmm0
	movsd	%xmm0, 312(%rsp)
	movsd	264(%rsp), %xmm0
	mulsd	88(%r12), %xmm0
	movsd	%xmm0, 320(%rsp)
	movsd	288(%rsp), %xmm0
	addsd	96(%r12), %xmm0
	mulsd	72(%r12), %xmm0
	movsd	%xmm0, 328(%rsp)

	/* U_R, F_R */
	movsd	8(%r13), %xmm0
	mulsd	%xmm0, %xmm0
	movsd	16(%r13), %xmm1
	mulsd	%xmm1, %xmm1
	movsd	24(%r13), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	movsd	0(%r13), %xmm3
	mulsd	.LC_05(%rip), %xmm3
	mulsd	%xmm0, %xmm3
	addsd	48(%r13), %xmm3		/* E_R */
	movsd	%xmm3, 368(%rsp)
	movsd	0(%r13), %xmm0
	movsd	%xmm0, 336(%rsp)
	mulsd	8(%r13), %xmm0
	movsd	%xmm0, 344(%rsp)
	movsd	0(%r13), %xmm1
	mulsd	16(%r13), %xmm1
	movsd	%xmm1, 352(%rsp)
	movsd	0(%r13), %xmm2
	mulsd	24(%r13), %xmm2
	movsd	%xmm2, 360(%rsp)
	movsd	%xmm0, 376(%rsp)
	mulsd	8(%r13), %xmm0
	addsd	32(%r13), %xmm0
	movsd	%xmm0, 384(%rsp)
	movsd	344(%rsp), %xmm0
	mulsd	16(%r13), %xmm0
	movsd	%xmm0, 392(%rsp)
	movsd	344(%rsp), %xmm0
	mulsd	24(%r13), %xmm0
	movsd	%xmm0, 400(%rsp)
	movsd	368(%rsp), %xmm0
	addsd	32(%r13), %xmm0
	mulsd	8(%r13), %xmm0
	movsd	%xmm0, 408(%rsp)

	/* sound speeds and wave speeds */
	movsd	104(%r12), %xmm0		/* gamma_L */
	mulsd	96(%r12), %xmm0
	divsd	64(%r12), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, 456(%rsp)		/* c_L */
	movsd	40(%r13), %xmm0			/* gamma_R */
	mulsd	32(%r13), %xmm0
	divsd	0(%r13), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, 464(%rsp)		/* c_R */
	movsd	72(%r12), %xmm0
	subsd	456(%rsp), %xmm0
	movsd	8(%r13), %xmm1
	subsd	464(%rsp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, 416(%rsp)		/* SL */
	movsd	72(%r12), %xmm0
	addsd	456(%rsp), %xmm0
	movsd	8(%r13), %xmm1
	addsd	464(%rsp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, 424(%rsp)		/* SR */

	cmpq	$0, 472(%rsp)
	je	.Lnonhybrid
	movq	(%r15), %rax			/* shock[cell f-1] */
	testq	%rax, %rax
	jne	.Lhybrid
	movq	8(%r15), %rax			/* shock[cell f] */
	testq	%rax, %rax
	je	.Lnonhybrid

.Lhybrid:
	/* plain HLL */
	movsd	416(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	ja	.LcopyFL			/* SL > 0 */
	movsd	424(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jb	.LcopyFR			/* SR < 0 */
	movsd	424(%rsp), %xmm2		/* SR */
	movsd	416(%rsp), %xmm3		/* SL */
	movapd	%xmm2, %xmm4
	subsd	%xmm3, %xmm4
	movsd	%xmm4, 448(%rsp)		/* SR-SL */
	movapd	%xmm2, %xmm5
	mulsd	%xmm3, %xmm5			/* SR*SL */
	movl	$5, %ecx
	xorl	%eax, %eax
.Lhllloop:
	movsd	296(%rsp,%rax), %xmm0
	mulsd	%xmm2, %xmm0			/* SR*FL[i] */
	movsd	376(%rsp,%rax), %xmm1
	mulsd	%xmm3, %xmm1			/* SL*FR[i] */
	subsd	%xmm1, %xmm0
	movsd	336(%rsp,%rax), %xmm1
	subsd	256(%rsp,%rax), %xmm1		/* UR-UL */
	mulsd	%xmm5, %xmm1
	addsd	%xmm1, %xmm0
	divsd	448(%rsp), %xmm0
	movsd	%xmm0, (%rbp,%rax)
	addq	$8, %rax
	decl	%ecx
	jnz	.Lhllloop
	jmp	.Lvisc

.Lnonhybrid:
	movsd	416(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jae	.LcopyFL			/* SL >= 0 */
	/* qs */
	movsd	344(%rsp), %xmm0		/* rhoR*uR */
	movsd	424(%rsp), %xmm1		/* SR */
	subsd	8(%r13), %xmm1			/* SR-uR */
	mulsd	%xmm1, %xmm0
	movsd	264(%rsp), %xmm2		/* rhoL*uL */
	movsd	416(%rsp), %xmm3		/* SL */
	subsd	72(%r12), %xmm3			/* SL-uL */
	mulsd	%xmm3, %xmm2
	subsd	%xmm2, %xmm0
	addsd	96(%r12), %xmm0
	subsd	32(%r13), %xmm0			/* numerator */
	movsd	0(%r13), %xmm4
	mulsd	%xmm1, %xmm4			/* rhoR*(SR-uR) */
	movsd	64(%r12), %xmm5
	mulsd	%xmm3, %xmm5			/* rhoL*(SL-uL) */
	subsd	%xmm5, %xmm4			/* denominator */
	divsd	%xmm4, %xmm0			/* qs */
	movsd	%xmm0, 432(%rsp)
	/* ps */
	movsd	416(%rsp), %xmm2
	subsd	72(%r12), %xmm2
	movsd	64(%r12), %xmm1
	mulsd	%xmm2, %xmm1
	movsd	432(%rsp), %xmm3
	subsd	72(%r12), %xmm3
	mulsd	%xmm3, %xmm1
	addsd	96(%r12), %xmm1
	movsd	%xmm1, 440(%rsp)		/* ps */
	movsd	432(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jae	.LstarL				/* qs >= 0 */
	movsd	424(%rsp), %xmm0
	ucomisd	%xmm1, %xmm0
	jae	.LstarR				/* SR >= 0 */
	jmp	.LcopyFR

.LstarL:
	leaq	64(%r12), %r10			/* state K = L */
	leaq	256(%rsp), %rdx			/* U_K */
	leaq	296(%rsp), %r9			/* F_K */
	leaq	416(%rsp), %r8			/* &S */
	jmp	.Lstar
.LstarR:
	movq	%r13, %r10			/* state K = R */
	leaq	336(%rsp), %rdx
	leaq	376(%rsp), %r9
	leaq	424(%rsp), %r8

.Lstar:
	movsd	(%r8), %xmm0
	subsd	432(%rsp), %xmm0
	movsd	%xmm0, 448(%rsp)		/* d = S-qs */
	movsd	(%r8), %xmm0
	subsd	8(%r10), %xmm0			/* S-uK */
	/* i = 0 */
	movsd	0(%r10), %xmm1
	mulsd	%xmm0, %xmm1
	movapd	%xmm1, %xmm2
	divsd	448(%rsp), %xmm2		/* U*_0 */
	movapd	%xmm2, %xmm3
	subsd	0(%rdx), %xmm3
	mulsd	(%r8), %xmm3
	addsd	0(%r9), %xmm3
	movsd	%xmm3, 0(%rbp)
	/* i = 1 */
	movapd	%xmm2, %xmm3
	mulsd	432(%rsp), %xmm3		/* U*_1 = U*_0*qs */
	subsd	8(%rdx), %xmm3
	mulsd	(%r8), %xmm3
	addsd	8(%r9), %xmm3
	movsd	%xmm3, 8(%rbp)
	/* i = 2 */
	movsd	0(%r10), %xmm3
	mulsd	16(%r10), %xmm3
	mulsd	%xmm0, %xmm3
	divsd	448(%rsp), %xmm3
	subsd	16(%rdx), %xmm3
	mulsd	(%r8), %xmm3
	addsd	16(%r9), %xmm3
	movsd	%xmm3, 16(%rbp)
	/* i = 3 */
	movsd	0(%r10), %xmm3
	mulsd	24(%r10), %xmm3
	mulsd	%xmm0, %xmm3
	divsd	448(%rsp), %xmm3
	subsd	24(%rdx), %xmm3
	mulsd	(%r8), %xmm3
	addsd	24(%r9), %xmm3
	movsd	%xmm3, 24(%rbp)
	/* i = 4 */
	movsd	32(%rdx), %xmm3		/* E_K */
	mulsd	%xmm0, %xmm3
	divsd	448(%rsp), %xmm3
	movsd	440(%rsp), %xmm4	/* ps */
	mulsd	432(%rsp), %xmm4	/* ps*qs */
	movsd	32(%r10), %xmm5	/* p_K */
	mulsd	8(%r10), %xmm5		/* p_K*u_K */
	subsd	%xmm5, %xmm4
	divsd	448(%rsp), %xmm4
	addsd	%xmm4, %xmm3
	subsd	32(%rdx), %xmm3
	mulsd	(%r8), %xmm3
	addsd	32(%r9), %xmm3
	movsd	%xmm3, 32(%rbp)
	jmp	.Lvisc

.LcopyFL:
	movsd	296(%rsp), %xmm0
	movsd	%xmm0, 0(%rbp)
	movsd	304(%rsp), %xmm0
	movsd	%xmm0, 8(%rbp)
	movsd	312(%rsp), %xmm0
	movsd	%xmm0, 16(%rbp)
	movsd	320(%rsp), %xmm0
	movsd	%xmm0, 24(%rbp)
	movsd	328(%rsp), %xmm0
	movsd	%xmm0, 32(%rbp)
	jmp	.Lvisc

.LcopyFR:
	movsd	376(%rsp), %xmm0
	movsd	%xmm0, 0(%rbp)
	movsd	384(%rsp), %xmm0
	movsd	%xmm0, 8(%rbp)
	movsd	392(%rsp), %xmm0
	movsd	%xmm0, 16(%rbp)
	movsd	400(%rsp), %xmm0
	movsd	%xmm0, 24(%rbp)
	movsd	408(%rsp), %xmm0
	movsd	%xmm0, 32(%rbp)
	jmp	.Lvisc

.Lzero_flux:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, 0(%rbp)
	movsd	%xmm0, 8(%rbp)
	movsd	%xmm0, 16(%rbp)
	movsd	%xmm0, 24(%rbp)
	movsd	%xmm0, 32(%rbp)

	/* ================= 4. artificial viscosity =============== */
.Lvisc:
	movsd	8(%rbx), %xmm0			/* u_B */
	subsd	-48(%rbx), %xmm0		/* u_B - u_A */
	xorpd	%xmm1, %xmm1
	subsd	%xmm0, %xmm1			/* -(u_B-u_A) */
	xorpd	%xmm2, %xmm2
	maxsd	%xmm2, %xmm1			/* max(-du,0) */
	mulsd	528(%rsp), %xmm1		/* nu */
	movsd	%xmm1, %xmm15

	/* mass */
	movsd	-56(%rbx), %xmm2
	subsd	0(%rbx), %xmm2
	mulsd	%xmm15, %xmm2
	addsd	%xmm2, 0(%rbp)
	/* x momentum */
	movsd	-56(%rbx), %xmm2
	mulsd	-48(%rbx), %xmm2
	movsd	0(%rbx), %xmm3
	mulsd	8(%rbx), %xmm3
	subsd	%xmm3, %xmm2
	mulsd	%xmm15, %xmm2
	addsd	%xmm2, 8(%rbp)
	/* y momentum */
	movsd	-56(%rbx), %xmm2
	mulsd	-40(%rbx), %xmm2
	movsd	0(%rbx), %xmm3
	mulsd	16(%rbx), %xmm3
	subsd	%xmm3, %xmm2
	mulsd	%xmm15, %xmm2
	addsd	%xmm2, 16(%rbp)
	/* z momentum */
	movsd	-56(%rbx), %xmm2
	mulsd	-32(%rbx), %xmm2
	movsd	0(%rbx), %xmm3
	mulsd	24(%rbx), %xmm3
	subsd	%xmm3, %xmm2
	mulsd	%xmm15, %xmm2
	addsd	%xmm2, 24(%rbp)
	/* energy */
	movsd	-48(%rbx), %xmm2
	mulsd	%xmm2, %xmm2
	movsd	-40(%rbx), %xmm3
	mulsd	%xmm3, %xmm3
	movsd	-32(%rbx), %xmm4
	mulsd	%xmm4, %xmm4
	addsd	%xmm3, %xmm2
	addsd	%xmm4, %xmm2		/* sum A */
	movsd	-56(%rbx), %xmm3
	mulsd	.LC_05(%rip), %xmm3
	mulsd	%xmm2, %xmm3
	addsd	-8(%rbx), %xmm3		/* C_A[4] */
	movsd	8(%rbx), %xmm2
	mulsd	%xmm2, %xmm2
	movsd	16(%rbx), %xmm4
	mulsd	%xmm4, %xmm4
	movsd	24(%rbx), %xmm5
	mulsd	%xmm5, %xmm5
	addsd	%xmm4, %xmm2
	addsd	%xmm5, %xmm2		/* sum B */
	movsd	0(%rbx), %xmm4
	mulsd	.LC_05(%rip), %xmm4
	mulsd	%xmm2, %xmm4
	addsd	48(%rbx), %xmm4		/* C_B[4] */
	subsd	%xmm4, %xmm3
	mulsd	%xmm15, %xmm3
	addsd	%xmm3, 32(%rbp)

.Lskip_flux:
	movl	$1, %r11d
	movq	%r12, %rax
	movq	%r13, %r12
	movq	%rax, %r13
	addq	$56, %rbx
	addq	$40, %rbp
	addq	$8, %r15
	decq	%r14
	jnz	.Lloop

	addq	$0x218, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	spark_faceflux, .-spark_faceflux

	.section .rodata
	.align 16
.LC_abs:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.align 8
.LC_one:	.double 1.0
.LC_05:		.double 0.5
.LC_01:		.double 0.1
.LC_06:		.double 0.6
.LC_03:		.double 0.3
.LC_025:	.double 0.25
.LC_1312:	.double 1.0833333333333333
.LC_085:	.double 0.85
.LC_075:	.double 0.75
.LC_5:		.double 5.0
.LC_6:		.double 6.0
.LC_7:		.double 7.0
.LC_11:		.double 11.0
.LC_1e99:	.double 1.0e-99
.LC_1e36:	.double 1.0e-36
