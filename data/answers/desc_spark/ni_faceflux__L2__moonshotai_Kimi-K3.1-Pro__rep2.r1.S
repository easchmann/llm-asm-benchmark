	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function

	/* Construct the five conserved variables and five physical fluxes
	   for one reconstructed state. */
	.macro MAKE_STATE st, fb, ub
	movsd	0(\st), %xmm0		/* rho */
	movsd	8(\st), %xmm1		/* u */
	movsd	16(\st), %xmm2		/* v */
	movsd	24(\st), %xmm3		/* w */
	movsd	32(\st), %xmm4		/* p */

	movapd	%xmm0, %xmm5
	mulsd	%xmm1, %xmm5		/* rho*u */
	movsd	%xmm5, \fb(%rbp)
	movsd	%xmm5, \ub+8(%rbp)

	movapd	%xmm5, %xmm6
	mulsd	%xmm1, %xmm6
	addsd	%xmm4, %xmm6
	movsd	%xmm6, \fb+8(%rbp)

	movapd	%xmm5, %xmm6
	mulsd	%xmm2, %xmm6
	movsd	%xmm6, \fb+16(%rbp)

	movapd	%xmm5, %xmm6
	mulsd	%xmm3, %xmm6
	movsd	%xmm6, \fb+24(%rbp)

	movsd	%xmm0, \ub(%rbp)
	movapd	%xmm0, %xmm6
	mulsd	%xmm2, %xmm6
	movsd	%xmm6, \ub+16(%rbp)
	movapd	%xmm0, %xmm6
	mulsd	%xmm3, %xmm6
	movsd	%xmm6, \ub+24(%rbp)

	movapd	%xmm1, %xmm8
	mulsd	%xmm1, %xmm8
	movapd	%xmm2, %xmm6
	mulsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm8
	movapd	%xmm3, %xmm6
	mulsd	%xmm3, %xmm6
	addsd	%xmm6, %xmm8
	mulsd	%xmm0, %xmm8
	mulsd	.LC_half(%rip), %xmm8
	addsd	48(\st), %xmm8		/* E */
	movsd	%xmm8, \ub+32(%rbp)

	addsd	%xmm4, %xmm8
	mulsd	%xmm1, %xmm8
	movsd	%xmm8, \fb+32(%rbp)
	.endm

	/* Construct U*_s.  The wave speed is at scalar stack offset wave,
	   the non-starred conserved state is at ub, and the result at us. */
	.macro MAKE_USTAR st, wave, ub, us
	movsd	\wave(%rbp), %xmm0
	subsd	8(\st), %xmm0		/* N = S-u */
	movsd	\wave(%rbp), %xmm1
	subsd	-112(%rbp), %xmm1	/* D = S-q* */

	movsd	0(\st), %xmm2
	mulsd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2		/* rho* */
	movsd	%xmm2, \us(%rbp)

	movapd	%xmm2, %xmm3
	mulsd	-112(%rbp), %xmm3
	movsd	%xmm3, \us+8(%rbp)

	movapd	%xmm2, %xmm3
	mulsd	16(\st), %xmm3
	movsd	%xmm3, \us+16(%rbp)

	movapd	%xmm2, %xmm3
	mulsd	24(\st), %xmm3
	movsd	%xmm3, \us+24(%rbp)

	movsd	\ub+32(%rbp), %xmm3
	mulsd	%xmm0, %xmm3		/* E*N */
	movsd	-120(%rbp), %xmm4
	mulsd	-112(%rbp), %xmm4	/* p* q* */
	addsd	%xmm4, %xmm3
	movsd	32(\st), %xmm4
	mulsd	8(\st), %xmm4
	subsd	%xmm4, %xmm3
	divsd	%xmm1, %xmm3
	movsd	%xmm3, \us+32(%rbp)
	.endm

	/* Add one momentum component of the artificial viscosity. */
	.macro VISC_MOM off
	movsd	0(%r8), %xmm0
	mulsd	\off(%r8), %xmm0
	movsd	0(%r9), %xmm1
	mulsd	\off(%r9), %xmm1
	subsd	%xmm1, %xmm0
	mulsd	%xmm7, %xmm0
	addsd	\off(%r15), %xmm0
	movsd	%xmm0, \off(%r15)
	.endm


ni_faceflux:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$400, %rsp

	movq	%rdi, %r12		/* n */
	movq	%rsi, %r13		/* q */
	movq	%rdx, %r14		/* shock */
	movq	%r8, %r15		/* flux */

	movsd	%xmm0, -48(%rbp)	/* tiny */
	movsd	%xmm1, -56(%rbp)	/* smalldens */
	movsd	%xmm2, -64(%rbp)	/* smallpres */
	movsd	%xmm3, -72(%rbp)	/* cvisc */
	movq	%rcx, -80(%rbp)		/* hybrid */

	/* Scratch reconstruction storage: for every C=-1..n, a block of
	   14 doubles, Q+ in the first seven and Q- in the second seven. */
	leaq	2(%r12), %rax
	imulq	$112, %rax, %rax
	addq	$15, %rax
	andq	$-16, %rax
	subq	%rax, %rsp
	movq	%rsp, %rbx

	leaq	112(%r13), %rsi		/* original q_0 for C=-1 */
	movq	%rbx, %r10		/* current reconstruction block */
	leaq	2(%r12), %r11		/* n+2 cells */

.Lcell_loop:
	/* Flattening coefficient for this cell. */
	movsd	88(%rsi), %xmm0
	subsd	-24(%rsi), %xmm0
	andpd	.LC_absmask(%rip), %xmm0
	movapd	%xmm0, %xmm8		/* Delta p */

	movsd	144(%rsi), %xmm1
	subsd	-80(%rsi), %xmm1
	andpd	.LC_absmask(%rip), %xmm1
	maxsd	.LC_eta(%rip), %xmm1

	movapd	%xmm8, %xmm2
	divsd	%xmm1, %xmm2		/* b */

	movsd	.LC_0p85(%rip), %xmm3
	subsd	%xmm2, %xmm3
	divsd	.LC_0p1(%rip), %xmm3
	minsd	.LC_one(%rip), %xmm3
	xorpd	%xmm4, %xmm4
	maxsd	%xmm4, %xmm3		/* a */

	movsd	40(%rsi), %xmm5
	mulsd	32(%rsi), %xmm5
	movapd	%xmm8, %xmm6
	divsd	%xmm5, %xmm6		/* Z */

	movsd	.LC_0p75(%rip), %xmm7
	subsd	%xmm6, %xmm7
	divsd	.LC_half(%rip), %xmm7
	minsd	.LC_one(%rip), %xmm7

	movsd	64(%rsi), %xmm0		/* u_{C+1} */
	comisd	8(%rsi), %xmm0
	jae	.Lflatten_one
	maxsd	%xmm3, %xmm7
	jmp	.Lflatten_store
.Lflatten_one:
	movsd	.LC_one(%rip), %xmm7
.Lflatten_store:
	movsd	%xmm7, -88(%rbp)	/* f_C */

	xorl	%edi, %edi		/* variable byte offset, 0..48 */
.Lvariable_loop:
	movq	%rsi, %r9
	addq	%rdi, %r9

	/* beta1 */
	movsd	-112(%r9), %xmm0
	movsd	-56(%r9), %xmm1
	mulsd	.LC_two(%rip), %xmm1
	subsd	%xmm1, %xmm0
	addsd	0(%r9), %xmm0
	mulsd	%xmm0, %xmm0
	mulsd	.LC_thirteen_twelfths(%rip), %xmm0

	movsd	-112(%r9), %xmm1
	movsd	-56(%r9), %xmm2
	mulsd	.LC_four(%rip), %xmm2
	subsd	%xmm2, %xmm1
	movsd	0(%r9), %xmm2
	mulsd	.LC_three(%rip), %xmm2
	addsd	%xmm2, %xmm1
	mulsd	%xmm1, %xmm1
	mulsd	.LC_quarter(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -96(%rbp)

	/* beta2 */
	movsd	-56(%r9), %xmm0
	movsd	0(%r9), %xmm1
	mulsd	.LC_two(%rip), %xmm1
	subsd	%xmm1, %xmm0
	addsd	56(%r9), %xmm0
	mulsd	%xmm0, %xmm0
	mulsd	.LC_thirteen_twelfths(%rip), %xmm0

	movsd	-56(%r9), %xmm1
	subsd	56(%r9), %xmm1
	mulsd	%xmm1, %xmm1
	mulsd	.LC_quarter(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -104(%rbp)

	/* beta3 */
	movsd	0(%r9), %xmm0
	movsd	56(%r9), %xmm1
	mulsd	.LC_two(%rip), %xmm1
	subsd	%xmm1, %xmm0
	addsd	112(%r9), %xmm0
	mulsd	%xmm0, %xmm0
	mulsd	.LC_thirteen_twelfths(%rip), %xmm0

	movsd	0(%r9), %xmm1
	mulsd	.LC_three(%rip), %xmm1
	movsd	56(%r9), %xmm2
	mulsd	.LC_four(%rip), %xmm2
	subsd	%xmm2, %xmm1
	addsd	112(%r9), %xmm1
	mulsd	%xmm1, %xmm1
	mulsd	.LC_quarter(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -112(%rbp)

	movsd	-96(%rbp), %xmm0
	subsd	-112(%rbp), %xmm0
	andpd	.LC_absmask(%rip), %xmm0
	movsd	%xmm0, -120(%rbp)	/* tau5 */

	/* Positive-biased nonlinear weights, with g+ = (0.1,0.6,0.3). */
	movsd	-96(%rbp), %xmm0
	addsd	.LC_weno_eps(%rip), %xmm0
	movsd	-120(%rbp), %xmm1
	divsd	%xmm0, %xmm1
	addsd	.LC_one(%rip), %xmm1
	movsd	.LC_0p1(%rip), %xmm5
	mulsd	%xmm1, %xmm5

	movsd	-104(%rbp), %xmm0
	addsd	.LC_weno_eps(%rip), %xmm0
	movsd	-120(%rbp), %xmm1
	divsd	%xmm0, %xmm1
	addsd	.LC_one(%rip), %xmm1
	movsd	.LC_0p6(%rip), %xmm6
	mulsd	%xmm1, %xmm6

	movsd	-112(%rbp), %xmm0
	addsd	.LC_weno_eps(%rip), %xmm0
	movsd	-120(%rbp), %xmm1
	divsd	%xmm0, %xmm1
	addsd	.LC_one(%rip), %xmm1
	movsd	.LC_0p3(%rip), %xmm7
	mulsd	%xmm1, %xmm7

	movapd	%xmm5, %xmm8
	addsd	%xmm6, %xmm8
	addsd	%xmm7, %xmm8		/* sum alpha+ */

	/* P1 */
	movsd	-112(%r9), %xmm0
	mulsd	.LC_third(%rip), %xmm0
	movsd	-56(%r9), %xmm1
	mulsd	.LC_seven_sixths(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movsd	0(%r9), %xmm1
	mulsd	.LC_eleven_sixths(%rip), %xmm1
	addsd	%xmm1, %xmm0
	mulsd	%xmm5, %xmm0
	movapd	%xmm0, %xmm9

	/* P2 */
	movsd	-56(%r9), %xmm0
	mulsd	.LC_sixth(%rip), %xmm0
	movsd	0(%r9), %xmm1
	mulsd	.LC_five_sixths(%rip), %xmm1
	movsd	56(%r9), %xmm2
	mulsd	.LC_third(%rip), %xmm2
	addsd	%xmm2, %xmm1
	subsd	%xmm0, %xmm1
	mulsd	%xmm6, %xmm1
	addsd	%xmm1, %xmm9

	/* P3 */
	movsd	0(%r9), %xmm0
	mulsd	.LC_third(%rip), %xmm0
	movsd	56(%r9), %xmm1
	mulsd	.LC_five_sixths(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	112(%r9), %xmm1
	mulsd	.LC_sixth(%rip), %xmm1
	subsd	%xmm1, %xmm0
	mulsd	%xmm7, %xmm0
	addsd	%xmm0, %xmm9
	divsd	%xmm8, %xmm9

	/* Flattened Q+ */
	movsd	-88(%rbp), %xmm0
	movapd	%xmm9, %xmm1
	mulsd	%xmm0, %xmm1
	movsd	.LC_one(%rip), %xmm2
	subsd	%xmm0, %xmm2
	mulsd	0(%r9), %xmm2
	addsd	%xmm2, %xmm1
	movsd	%xmm1, 0(%r10,%rdi)

	/* Negative-biased nonlinear weights, g- = (0.3,0.6,0.1). */
	movsd	-96(%rbp), %xmm0
	addsd	.LC_weno_eps(%rip), %xmm0
	movsd	-120(%rbp), %xmm1
	divsd	%xmm0, %xmm1
	addsd	.LC_one(%rip), %xmm1
	movsd	.LC_0p3(%rip), %xmm5
	mulsd	%xmm1, %xmm5

	movsd	-104(%rbp), %xmm0
	addsd	.LC_weno_eps(%rip), %xmm0
	movsd	-120(%rbp), %xmm1
	divsd	%xmm0, %xmm1
	addsd	.LC_one(%rip), %xmm1
	movsd	.LC_0p6(%rip), %xmm6
	mulsd	%xmm1, %xmm6

	movsd	-112(%rbp), %xmm0
	addsd	.LC_weno_eps(%rip), %xmm0
	movsd	-120(%rbp), %xmm1
	divsd	%xmm0, %xmm1
	addsd	.LC_one(%rip), %xmm1
	movsd	.LC_0p1(%rip), %xmm7
	mulsd	%xmm1, %xmm7

	movapd	%xmm5, %xmm8
	addsd	%xmm6, %xmm8
	addsd	%xmm7, %xmm8

	/* M1 */
	movsd	-56(%r9), %xmm0
	mulsd	.LC_five_sixths(%rip), %xmm0
	movsd	0(%r9), %xmm1
	mulsd	.LC_third(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	-112(%r9), %xmm1
	mulsd	.LC_sixth(%rip), %xmm1
	subsd	%xmm1, %xmm0
	mulsd	%xmm5, %xmm0
	movapd	%xmm0, %xmm9

	/* M2 */
	movsd	0(%r9), %xmm0
	mulsd	.LC_five_sixths(%rip), %xmm0
	movsd	-56(%r9), %xmm1
	mulsd	.LC_third(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	56(%r9), %xmm1
	mulsd	.LC_sixth(%rip), %xmm1
	subsd	%xmm1, %xmm0
	mulsd	%xmm6, %xmm0
	addsd	%xmm0, %xmm9

	/* M3 */
	movsd	0(%r9), %xmm0
	mulsd	.LC_eleven_sixths(%rip), %xmm0
	movsd	112(%r9), %xmm1
	mulsd	.LC_third(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	56(%r9), %xmm1
	mulsd	.LC_seven_sixths(%rip), %xmm1
	subsd	%xmm1, %xmm0
	mulsd	%xmm7, %xmm0
	addsd	%xmm0, %xmm9
	divsd	%xmm8, %xmm9

	/* Flattened Q- */
	movsd	-88(%rbp), %xmm0
	movapd	%xmm9, %xmm1
	mulsd	%xmm0, %xmm1
	movsd	.LC_one(%rip), %xmm2
	subsd	%xmm0, %xmm2
	mulsd	0(%r9), %xmm2
	addsd	%xmm2, %xmm1
	movsd	%xmm1, 56(%r10,%rdi)

	/* Monotonicity safeguard. */
	movsd	0(%r10,%rdi), %xmm0
	subsd	0(%r9), %xmm0
	movsd	0(%r9), %xmm1
	subsd	56(%r10,%rdi), %xmm1
	mulsd	%xmm1, %xmm0
	xorpd	%xmm2, %xmm2
	comisd	%xmm2, %xmm0
	ja	.Lreconstruction_keep
	movsd	0(%r9), %xmm0
	movsd	%xmm0, 0(%r10,%rdi)
	movsd	%xmm0, 56(%r10,%rdi)
.Lreconstruction_keep:
	addq	$8, %rdi
	cmpq	$56, %rdi
	jne	.Lvariable_loop

	addq	$56, %rsi
	addq	$112, %r10
	decq	%r11
	jnz	.Lcell_loop

	/* Face loop. */
	movq	%rbx, %rsi		/* Q+ at A for face zero */
	leaq	168(%rbx), %rdi		/* Q- at B for face zero */
	leaq	112(%r13), %r8		/* original cell A */
	leaq	56(%r8), %r9		/* original cell B */
	movq	%r14, %r10		/* &shock[f] */
	leaq	1(%r12), %r11		/* n+1 faces */

.Lface_loop:
	/* Density and pressure floors on both reconstructed states. */
	movsd	0(%rsi), %xmm0
	maxsd	-56(%rbp), %xmm0
	movsd	%xmm0, 0(%rsi)
	movsd	32(%rsi), %xmm0
	maxsd	-64(%rbp), %xmm0
	movsd	%xmm0, 32(%rsi)

	movsd	0(%rdi), %xmm0
	maxsd	-56(%rbp), %xmm0
	movsd	%xmm0, 0(%rdi)
	movsd	32(%rdi), %xmm0
	maxsd	-64(%rbp), %xmm0
	movsd	%xmm0, 32(%rdi)

	/* The floors make all four values strictly positive. */
	movsd	-48(%rbp), %xmm1
	movsd	0(%rsi), %xmm0
	comisd	%xmm1, %xmm0
	jb	.Lzero_riemann
	movsd	32(%rsi), %xmm0
	comisd	%xmm1, %xmm0
	jb	.Lzero_riemann
	movsd	0(%rdi), %xmm0
	comisd	%xmm1, %xmm0
	jb	.Lzero_riemann
	movsd	32(%rdi), %xmm0
	comisd	%xmm1, %xmm0
	jb	.Lzero_riemann

	/* Signal speeds. */
	movsd	40(%rsi), %xmm0
	mulsd	32(%rsi), %xmm0
	divsd	0(%rsi), %xmm0
	sqrtsd	%xmm0, %xmm0		/* c_L */
	movsd	8(%rsi), %xmm1		/* u_L */
	movapd	%xmm1, %xmm2
	subsd	%xmm0, %xmm2
	movapd	%xmm1, %xmm5
	addsd	%xmm0, %xmm5

	movsd	40(%rdi), %xmm3
	mulsd	32(%rdi), %xmm3
	divsd	0(%rdi), %xmm3
	sqrtsd	%xmm3, %xmm3		/* c_R */
	movsd	8(%rdi), %xmm4		/* u_R */
	movapd	%xmm4, %xmm6
	subsd	%xmm3, %xmm6
	movapd	%xmm4, %xmm7
	addsd	%xmm3, %xmm7

	minsd	%xmm6, %xmm2
	maxsd	%xmm7, %xmm5
	movsd	%xmm2, -96(%rbp)	/* S_L */
	movsd	%xmm5, -104(%rbp)	/* S_R */

	MAKE_STATE %rsi, -224, -304	/* FL and UL */
	MAKE_STATE %rdi, -264, -344	/* FR and UR */

	/* Hybrid solver is used only at flagged faces. */
	cmpq	$0, -80(%rbp)
	je	.Lhllc_setup
	movq	0(%r10), %rax
	orq	8(%r10), %rax
	testq	%rax, %rax
	je	.Lhllc_setup

	movsd	-96(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	ja	.Lcopy_fl		/* S_L > 0 */
	movsd	-104(%rbp), %xmm0
	comisd	%xmm1, %xmm0
	jb	.Lcopy_fr		/* S_R < 0 */
	jmp	.Lhll_flux

.Lhllc_setup:
	/* Supersonic left-going case needs no star-state calculation. */
	movsd	-96(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	jae	.Lcopy_fl

	/* q* and p*. */
	movsd	-104(%rbp), %xmm0
	subsd	8(%rdi), %xmm0
	mulsd	0(%rdi), %xmm0		/* rho_R (S_R-u_R) */
	movapd	%xmm0, %xmm6

	movsd	-96(%rbp), %xmm1
	subsd	8(%rsi), %xmm1
	mulsd	0(%rsi), %xmm1		/* rho_L (S_L-u_L) */
	movapd	%xmm1, %xmm7

	mulsd	8(%rdi), %xmm6
	mulsd	8(%rsi), %xmm7
	subsd	%xmm7, %xmm6
	movsd	32(%rsi), %xmm2
	subsd	32(%rdi), %xmm2
	addsd	%xmm2, %xmm6

	subsd	%xmm1, %xmm0		/* denominator */
	divsd	%xmm0, %xmm6
	movsd	%xmm6, -112(%rbp)	/* q* */

	movapd	%xmm6, %xmm2
	subsd	8(%rsi), %xmm2
	mulsd	%xmm1, %xmm2
	addsd	32(%rsi), %xmm2
	movsd	%xmm2, -120(%rbp)	/* p* */

	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm6
	jae	.Lhllc_left_star

	movsd	-104(%rbp), %xmm0
	comisd	%xmm1, %xmm0
	jae	.Lhllc_right_star
	jmp	.Lcopy_fr

.Lhllc_left_star:
	MAKE_USTAR %rsi, -96, -304, -384
	jmp	.Lstar_left

.Lhllc_right_star:
	MAKE_USTAR %rdi, -104, -344, -424
	jmp	.Lstar_right

.Lcopy_fl:
	leaq	-224(%rbp), %rax
	jmp	.Lcopy_flux_common
.Lcopy_fr:
	leaq	-264(%rbp), %rax
.Lcopy_flux_common:
	xorl	%ecx, %ecx
.Lcopy_flux_loop:
	movsd	0(%rax,%rcx,8), %xmm0
	movsd	%xmm0, 0(%r15,%rcx,8)
	incq	%rcx
	cmpq	$5, %rcx
	jne	.Lcopy_flux_loop
	jmp	.Lviscosity

.Lstar_left:
	leaq	-224(%rbp), %rax	/* FL */
	leaq	-304(%rbp), %rdx	/* UL */
	leaq	-384(%rbp), %r13	/* U*L */
	movsd	-96(%rbp), %xmm7	/* S_L */
	jmp	.Lstar_flux_common

.Lstar_right:
	leaq	-264(%rbp), %rax	/* FR */
	leaq	-344(%rbp), %rdx	/* UR */
	leaq	-424(%rbp), %r13	/* U*R */
	movsd	-104(%rbp), %xmm7	/* S_R */

.Lstar_flux_common:
	xorl	%ecx, %ecx
.Lstar_flux_loop:
	movsd	0(%r13,%rcx,8), %xmm0
	subsd	0(%rdx,%rcx,8), %xmm0
	mulsd	%xmm7, %xmm0
	addsd	0(%rax,%rcx,8), %xmm0
	movsd	%xmm0, 0(%r15,%rcx,8)
	incq	%rcx
	cmpq	$5, %rcx
	jne	.Lstar_flux_loop
	jmp	.Lviscosity

.Lhll_flux:
	movsd	-104(%rbp), %xmm5	/* S_R */
	movsd	-96(%rbp), %xmm6	/* S_L */
	movapd	%xmm5, %xmm7
	subsd	%xmm6, %xmm7		/* S_R-S_L */
	movapd	%xmm5, %xmm4
	mulsd	%xmm6, %xmm4		/* S_R*S_L */

	xorl	%ecx, %ecx
.Lhll_flux_loop:
	movsd	-224(%rbp,%rcx,8), %xmm0
	mulsd	%xmm5, %xmm0		/* S_R F_L */
	movsd	-264(%rbp,%rcx,8), %xmm1
	mulsd	%xmm6, %xmm1		/* S_L F_R */
	subsd	%xmm1, %xmm0

	movsd	-344(%rbp,%rcx,8), %xmm1
	subsd	-304(%rbp,%rcx,8), %xmm1 /* U_R-U_L */
	mulsd	%xmm4, %xmm1
	addsd	%xmm1, %xmm0
	divsd	%xmm7, %xmm0
	movsd	%xmm0, 0(%r15,%rcx,8)

	incq	%rcx
	cmpq	$5, %rcx
	jne	.Lhll_flux_loop
	jmp	.Lviscosity

.Lzero_riemann:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, 0(%r15)
	movsd	%xmm0, 8(%r15)
	movsd	%xmm0, 16(%r15)
	movsd	%xmm0, 24(%r15)
	movsd	%xmm0, 32(%r15)

.Lviscosity:
	/* nu = cvisc * max(u_A-u_B,0), using unreconstructed cells. */
	movsd	8(%r8), %xmm0
	subsd	8(%r9), %xmm0
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0
	mulsd	-72(%rbp), %xmm0
	movapd	%xmm0, %xmm7		/* nu */

	/* Mass contribution: nu*(rho_A-rho_B). */
	movsd	0(%r8), %xmm0
	subsd	0(%r9), %xmm0
	mulsd	%xmm7, %xmm0
	addsd	0(%r15), %xmm0
	movsd	%xmm0, 0(%r15)

	/* X-momentum contribution: nu*(rho_A*u_A-rho_B*u_B). */
	VISC_MOM 8

	/* Energy of the original cell A. */
	movsd	8(%r8), %xmm0
	mulsd	%xmm0, %xmm0
	movsd	16(%r8), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	24(%r8), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	mulsd	0(%r8), %xmm0
	mulsd	.LC_half(%rip), %xmm0
	addsd	48(%r8), %xmm0
	movapd	%xmm0, %xmm4		/* E_A */

	/* Energy of the original cell B. */
	movsd	8(%r9), %xmm0
	mulsd	%xmm0, %xmm0
	movsd	16(%r9), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	24(%r9), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	mulsd	0(%r9), %xmm0
	mulsd	.LC_half(%rip), %xmm0
	addsd	48(%r9), %xmm0

	subsd	%xmm0, %xmm4		/* E_A-E_B */
	mulsd	%xmm7, %xmm4
	addsd	32(%r15), %xmm4
	movsd	%xmm4, 32(%r15)

	addq	$112, %rsi
	addq	$112, %rdi
	addq	$56, %r8
	addq	$56, %r9
	addq	$8, %r10
	addq	$40, %r15
	decq	%r11
	jnz	.Lface_loop

	/* Discard both the dynamic reconstruction array and fixed locals,
	   then restore the callee-saved registers. */
	leaq	-40(%rbp), %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	ni_faceflux, .-ni_faceflux

	.section	.rodata
	.p2align	4
.LC_absmask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.LC_half:
	.double	0.5
.LC_eta:
	.double	1.0e-99
.LC_one:
	.double	1.0
.LC_0p85:
	.double	0.85
.LC_0p1:
	.double	0.1
.LC_0p75:
	.double	0.75
.LC_two:
	.double	2.0
.LC_four:
	.double	4.0
.LC_three:
	.double	3.0
.LC_thirteen_twelfths:
	.double	1.083333333333333333333333333333
.LC_quarter:
	.double	0.25
.LC_weno_eps:
	.double	1.0e-36
.LC_0p6:
	.double	0.6
.LC_0p3:
	.double	0.3
.LC_third:
	.double	0.333333333333333333333333333333
.LC_seven_sixths:
	.double	1.166666666666666666666666666667
.LC_eleven_sixths:
	.double	1.833333333333333333333333333333
.LC_sixth:
	.double	0.166666666666666666666666666667
.LC_five_sixths:
	.double	0.833333333333333333333333333333

	.section	.note.GNU-stack,"",@progbits
