.equ ARG_TINY,      -48
.equ ARG_SMALLDENS, -56
.equ ARG_SMALLPRES, -64
.equ ARG_CVISC,     -72
.equ ARG_HYBRID,    -80

.equ REC_COEF,  -88
.equ REC_B1,    -96
.equ REC_B2,   -104
.equ REC_B3,   -112
.equ REC_W1,   -120
.equ REC_W2,   -128
.equ REC_W3,   -136
.equ REC_DEN,  -144
.equ REC_RVAL, -152
.equ REC_LVAL, -160

.equ R_SL,    -168
.equ R_SR,    -176
.equ R_QS,    -184
.equ R_PS,    -192
.equ R_S,     -200
.equ R_K,     -208
.equ R_D,     -216
.equ R_RSTAR, -224
.equ R_ML,    -232
.equ R_MR,    -240
.equ R_NU,    -248

.equ LOC_U_L,    -304
.equ LOC_U_R,    -352
.equ LOC_F_L,    -400
.equ LOC_F_R,    -448
.equ LOC_U_STAR, -496

/*
 * Build the five conserved variables from a primitive state.
 * st = primitive-state pointer, up = output pointer.
 */
.macro BUILD_U st, up
	movsd	 0(\st), %xmm0		/* rho */
	movsd	 8(\st), %xmm1		/* u */
	movsd	16(\st), %xmm2		/* v */
	movsd	24(\st), %xmm3		/* w */
	movsd	32(\st), %xmm4		/* p */
	movsd	48(\st), %xmm5		/* internal energy / volume */

	movsd	%xmm0, 0(\up)

	movapd	%xmm0, %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, 8(\up)

	movapd	%xmm0, %xmm7
	mulsd	%xmm2, %xmm7
	movsd	%xmm7, 16(\up)

	movapd	%xmm0, %xmm8
	mulsd	%xmm3, %xmm8
	movsd	%xmm8, 24(\up)

	movapd	%xmm1, %xmm9
	mulsd	%xmm1, %xmm9
	movapd	%xmm2, %xmm10
	mulsd	%xmm2, %xmm10
	addsd	%xmm10, %xmm9
	movapd	%xmm3, %xmm10
	mulsd	%xmm3, %xmm10
	addsd	%xmm10, %xmm9
	mulsd	%xmm0, %xmm9
	mulsd	.LC_HALF(%rip), %xmm9
	addsd	%xmm5, %xmm9
	movsd	%xmm9, 32(\up)
.endm

/* Build both the conserved vector and the physical flux. */
.macro BUILD_UF st, up, fp
	BUILD_U \st, \up

	movsd	%xmm6, 0(\fp)

	movapd	%xmm6, %xmm10
	mulsd	%xmm1, %xmm10
	addsd	%xmm4, %xmm10
	movsd	%xmm10, 8(\fp)

	movapd	%xmm7, %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, 16(\fp)

	movapd	%xmm8, %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, 24(\fp)

	movapd	%xmm9, %xmm10
	addsd	%xmm4, %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, 32(\fp)
.endm

	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function
ni_faceflux:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$472, %rsp

	movq	%rdi, %r12		/* n */
	movq	%rsi, %r13		/* q */
	movq	%rdx, %r14		/* shock */
	movq	%r8,  %r15		/* flux */
	movq	%rcx, ARG_HYBRID(%rbp)
	movsd	%xmm0, ARG_TINY(%rbp)
	movsd	%xmm1, ARG_SMALLDENS(%rbp)
	movsd	%xmm2, ARG_SMALLPRES(%rbp)
	movsd	%xmm3, ARG_CVISC(%rbp)

	/*
	 * Reconstructed states: 112 bytes per cell, cells -1 through n.
	 * Bytes 0..55 are the right-face state and 56..111 the left-face state.
	 */
	leaq	2(%r12), %rax
	imulq	$112, %rax, %rax
	addq	$15, %rax
	andq	$-16, %rax
	subq	%rax, %rsp
	movq	%rsp, %rbx

	xorl	%r9d, %r9d		/* j = c + 1 */

.Lcell_loop:
	/* Pointer to primitive cell c = j-1. */
	leaq	2(%r9), %rax
	imulq	$56, %rax, %rax
	leaq	(%r13,%rax), %r11

	/* Pointer to this cell's reconstructed states. */
	movq	%r9, %rax
	imulq	$112, %rax, %rax
	leaq	(%rbx,%rax), %rdi

	/* Flattening: d = |p(c+1)-p(c-1)|. */
	movsd	88(%r11), %xmm0
	subsd	-24(%r11), %xmm0
	andpd	.LC_ABS(%rip), %xmm0

	/* b = d / max(|p(c+2)-p(c-2)|, 1e-99). */
	movsd	144(%r11), %xmm1
	subsd	-80(%r11), %xmm1
	andpd	.LC_ABS(%rip), %xmm1
	maxsd	.LC_BDEN(%rip), %xmm1
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2

	/* z = d / (gamma(c) * p(c)). */
	movsd	40(%r11), %xmm3
	mulsd	32(%r11), %xmm3
	movapd	%xmm0, %xmm4
	divsd	%xmm3, %xmm4

	/* Flattening is active only when u(c+1) < u(c). */
	movsd	64(%r11), %xmm5
	ucomisd	8(%r11), %xmm5
	jae	.Lflatten_one

	/* a = clamp((0.85-b)/0.10, 0, 1). */
	movsd	.LC_085(%rip), %xmm5
	subsd	%xmm2, %xmm5
	divsd	.LC_010(%rip), %xmm5
	xorpd	%xmm6, %xmm6
	maxsd	%xmm6, %xmm5
	movsd	.LC_ONE(%rip), %xmm7
	minsd	%xmm7, %xmm5

	/* Second coefficient, capped above at one. */
	movsd	.LC_075(%rip), %xmm6
	subsd	%xmm4, %xmm6
	divsd	.LC_050(%rip), %xmm6
	minsd	%xmm7, %xmm6

	maxsd	%xmm6, %xmm5
	minsd	%xmm7, %xmm5
	movsd	%xmm5, REC_COEF(%rbp)
	jmp	.Lflatten_done

.Lflatten_one:
	movsd	.LC_ONE(%rip), %xmm0
	movsd	%xmm0, REC_COEF(%rbp)

.Lflatten_done:
	xorl	%r8d, %r8d		/* primitive variable number */

.Lvar_loop:
	leaq	(%r11,%r8,8), %r10
	movsd	-112(%r10), %xmm0	/* s0 */
	movsd	-56(%r10), %xmm1	/* s1 */
	movsd	0(%r10), %xmm2		/* s2 */
	movsd	56(%r10), %xmm3		/* s3 */
	movsd	112(%r10), %xmm4	/* s4 */

	/* b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2. */
	movapd	%xmm0, %xmm5
	movapd	%xmm1, %xmm6
	addsd	%xmm6, %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm2, %xmm5

	movapd	%xmm0, %xmm6
	movapd	%xmm1, %xmm7
	mulsd	.LC_FOUR(%rip), %xmm7
	subsd	%xmm7, %xmm6
	movapd	%xmm2, %xmm7
	mulsd	.LC_THREE(%rip), %xmm7
	addsd	%xmm7, %xmm6

	mulsd	%xmm5, %xmm5
	mulsd	.LC_13_12(%rip), %xmm5
	mulsd	%xmm6, %xmm6
	mulsd	.LC_QUARTER(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, REC_B1(%rbp)

	/* b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2. */
	movapd	%xmm1, %xmm5
	movapd	%xmm2, %xmm6
	addsd	%xmm6, %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm3, %xmm5

	movapd	%xmm1, %xmm6
	subsd	%xmm3, %xmm6

	mulsd	%xmm5, %xmm5
	mulsd	.LC_13_12(%rip), %xmm5
	mulsd	%xmm6, %xmm6
	mulsd	.LC_QUARTER(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, REC_B2(%rbp)

	/* b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2. */
	movapd	%xmm2, %xmm5
	movapd	%xmm3, %xmm6
	addsd	%xmm6, %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm4, %xmm5

	movapd	%xmm2, %xmm6
	mulsd	.LC_THREE(%rip), %xmm6
	movapd	%xmm3, %xmm7
	mulsd	.LC_FOUR(%rip), %xmm7
	subsd	%xmm7, %xmm6
	addsd	%xmm4, %xmm6

	mulsd	%xmm5, %xmm5
	mulsd	.LC_13_12(%rip), %xmm5
	mulsd	%xmm6, %xmm6
	mulsd	.LC_QUARTER(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, REC_B3(%rbp)

	/* tau = |b1-b3|. */
	movsd	REC_B1(%rbp), %xmm5
	subsd	REC_B3(%rbp), %xmm5
	andpd	.LC_ABS(%rip), %xmm5

	/* c1, c2, c3 in xmm8, xmm9, xmm10. */
	movsd	REC_B1(%rbp), %xmm6
	addsd	.LC_EPS(%rip), %xmm6
	movapd	%xmm5, %xmm7
	divsd	%xmm6, %xmm7
	addsd	.LC_ONE(%rip), %xmm7
	movapd	%xmm7, %xmm8

	movsd	REC_B2(%rbp), %xmm6
	addsd	.LC_EPS(%rip), %xmm6
	movapd	%xmm5, %xmm7
	divsd	%xmm6, %xmm7
	addsd	.LC_ONE(%rip), %xmm7
	movapd	%xmm7, %xmm9

	movsd	REC_B3(%rbp), %xmm6
	addsd	.LC_EPS(%rip), %xmm6
	movapd	%xmm5, %xmm7
	divsd	%xmm6, %xmm7
	addsd	.LC_ONE(%rip), %xmm7
	movapd	%xmm7, %xmm10

	/* Right-face weights: 0.1*c1, 0.6*c2, 0.3*c3. */
	movapd	%xmm8, %xmm11
	mulsd	.LC_01(%rip), %xmm11
	movsd	%xmm11, REC_W1(%rbp)
	movapd	%xmm9, %xmm12
	mulsd	.LC_06(%rip), %xmm12
	movsd	%xmm12, REC_W2(%rbp)
	movapd	%xmm10, %xmm13
	mulsd	.LC_03(%rip), %xmm13
	movsd	%xmm13, REC_W3(%rbp)

	movsd	REC_W1(%rbp), %xmm14
	addsd	REC_W2(%rbp), %xmm14
	addsd	REC_W3(%rbp), %xmm14
	mulsd	.LC_SIX(%rip), %xmm14
	movsd	%xmm14, REC_DEN(%rbp)

	/* Weighted sum of unscaled right polynomials (the /6 is in REC_DEN). */
	movapd	%xmm0, %xmm11
	mulsd	.LC_TWO(%rip), %xmm11
	movapd	%xmm1, %xmm12
	mulsd	.LC_SEVEN(%rip), %xmm12
	subsd	%xmm12, %xmm11
	movapd	%xmm2, %xmm12
	mulsd	.LC_ELEVEN(%rip), %xmm12
	addsd	%xmm12, %xmm11
	mulsd	REC_W1(%rbp), %xmm11

	xorpd	%xmm12, %xmm12
	subsd	%xmm1, %xmm12
	movapd	%xmm2, %xmm13
	mulsd	.LC_FIVE(%rip), %xmm13
	addsd	%xmm13, %xmm12
	movapd	%xmm3, %xmm13
	mulsd	.LC_TWO(%rip), %xmm13
	addsd	%xmm13, %xmm12
	mulsd	REC_W2(%rbp), %xmm12
	addsd	%xmm12, %xmm11

	movapd	%xmm2, %xmm12
	mulsd	.LC_TWO(%rip), %xmm12
	movapd	%xmm3, %xmm13
	mulsd	.LC_FIVE(%rip), %xmm13
	addsd	%xmm13, %xmm12
	subsd	%xmm4, %xmm12
	mulsd	REC_W3(%rbp), %xmm12
	addsd	%xmm12, %xmm11

	divsd	REC_DEN(%rbp), %xmm11
	movsd	%xmm11, REC_RVAL(%rbp)

	/* Left-face weights: 0.3*c1, 0.6*c2, 0.1*c3. */
	movapd	%xmm8, %xmm11
	mulsd	.LC_03(%rip), %xmm11
	movsd	%xmm11, REC_W1(%rbp)
	movapd	%xmm9, %xmm12
	mulsd	.LC_06(%rip), %xmm12
	movsd	%xmm12, REC_W2(%rbp)
	movapd	%xmm10, %xmm13
	mulsd	.LC_01(%rip), %xmm13
	movsd	%xmm13, REC_W3(%rbp)

	movsd	REC_W1(%rbp), %xmm14
	addsd	REC_W2(%rbp), %xmm14
	addsd	REC_W3(%rbp), %xmm14
	mulsd	.LC_SIX(%rip), %xmm14
	movsd	%xmm14, REC_DEN(%rbp)

	/* Weighted sum of unscaled left polynomials. */
	xorpd	%xmm11, %xmm11
	subsd	%xmm0, %xmm11
	movapd	%xmm1, %xmm12
	mulsd	.LC_FIVE(%rip), %xmm12
	addsd	%xmm12, %xmm11
	movapd	%xmm2, %xmm12
	mulsd	.LC_TWO(%rip), %xmm12
	addsd	%xmm12, %xmm11
	mulsd	REC_W1(%rbp), %xmm11

	movapd	%xmm1, %xmm12
	mulsd	.LC_TWO(%rip), %xmm12
	movapd	%xmm2, %xmm13
	mulsd	.LC_FIVE(%rip), %xmm13
	addsd	%xmm13, %xmm12
	subsd	%xmm3, %xmm12
	mulsd	REC_W2(%rbp), %xmm12
	addsd	%xmm12, %xmm11

	movapd	%xmm2, %xmm12
	mulsd	.LC_ELEVEN(%rip), %xmm12
	movapd	%xmm3, %xmm13
	mulsd	.LC_SEVEN(%rip), %xmm13
	subsd	%xmm13, %xmm12
	movapd	%xmm4, %xmm13
	mulsd	.LC_TWO(%rip), %xmm13
	addsd	%xmm13, %xmm12
	mulsd	REC_W3(%rbp), %xmm12
	addsd	%xmm12, %xmm11

	divsd	REC_DEN(%rbp), %xmm11
	movsd	%xmm11, REC_LVAL(%rbp)

	/* Mix both states with the cell value. */
	movsd	REC_RVAL(%rbp), %xmm5
	mulsd	REC_COEF(%rbp), %xmm5
	movsd	.LC_ONE(%rip), %xmm6
	subsd	REC_COEF(%rbp), %xmm6
	mulsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, (%rdi,%r8,8)

	movsd	REC_LVAL(%rbp), %xmm7
	mulsd	REC_COEF(%rbp), %xmm7
	movsd	.LC_ONE(%rip), %xmm6
	subsd	REC_COEF(%rbp), %xmm6
	mulsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm7
	movsd	%xmm7, 56(%rdi,%r8,8)

	/* Monotonicity limiter. */
	subsd	%xmm2, %xmm5		/* right-s2 */
	movapd	%xmm2, %xmm6
	subsd	%xmm7, %xmm6		/* s2-left */
	mulsd	%xmm6, %xmm5
	xorpd	%xmm6, %xmm6
	ucomisd	%xmm6, %xmm5
	ja	.Lrecon_keep
	movsd	%xmm2, (%rdi,%r8,8)
	movsd	%xmm2, 56(%rdi,%r8,8)

.Lrecon_keep:
	incq	%r8
	cmpq	$7, %r8
	jb	.Lvar_loop

	/* Density and pressure floors for both face states. */
	movsd	0(%rdi), %xmm0
	maxsd	ARG_SMALLDENS(%rbp), %xmm0
	movsd	%xmm0, 0(%rdi)
	movsd	56(%rdi), %xmm0
	maxsd	ARG_SMALLDENS(%rbp), %xmm0
	movsd	%xmm0, 56(%rdi)

	movsd	32(%rdi), %xmm0
	maxsd	ARG_SMALLPRES(%rbp), %xmm0
	movsd	%xmm0, 32(%rdi)
	movsd	88(%rdi), %xmm0
	maxsd	ARG_SMALLPRES(%rbp), %xmm0
	movsd	%xmm0, 88(%rdi)

	incq	%r9
	leaq	2(%r12), %rax
	cmpq	%rax, %r9
	jb	.Lcell_loop

	/* Face loop. */
	xorl	%r9d, %r9d		/* f = 0 */

.Lface_loop:
	/* r10 = right state of cell f-1, r11 = left state of cell f. */
	movq	%r9, %rax
	imulq	$112, %rax, %rax
	leaq	(%rbx,%rax), %r10
	leaq	168(%r10), %r11

	/* r8 = &flux[5*f]. */
	leaq	(%r9,%r9,4), %rax
	leaq	(%r15,%rax,8), %r8

	/* Van Leer-style tiny-state cutoff. */
	movsd	0(%r10), %xmm0
	minsd	0(%r11), %xmm0
	minsd	32(%r10), %xmm0
	minsd	32(%r11), %xmm0
	ucomisd	ARG_TINY(%rbp), %xmm0
	jb	.Lzero_flux

	leaq	LOC_U_L(%rbp), %rdi
	leaq	LOC_F_L(%rbp), %rsi
	BUILD_UF %r10, %rdi, %rsi

	leaq	LOC_U_R(%rbp), %rdi
	leaq	LOC_F_R(%rbp), %rsi
	BUILD_UF %r11, %rdi, %rsi

	/* Sound speeds and Davis estimates. */
	movsd	40(%r10), %xmm0
	mulsd	32(%r10), %xmm0
	divsd	0(%r10), %xmm0
	sqrtsd	%xmm0, %xmm0

	movsd	8(%r10), %xmm1
	movapd	%xmm1, %xmm2
	subsd	%xmm0, %xmm2		/* uL-cL */
	movapd	%xmm1, %xmm3
	addsd	%xmm0, %xmm3		/* uL+cL */

	movsd	40(%r11), %xmm0
	mulsd	32(%r11), %xmm0
	divsd	0(%r11), %xmm0
	sqrtsd	%xmm0, %xmm0

	movsd	8(%r11), %xmm5
	movapd	%xmm5, %xmm6
	subsd	%xmm0, %xmm6
	minsd	%xmm6, %xmm2
	movsd	%xmm2, R_SL(%rbp)

	movapd	%xmm5, %xmm6
	addsd	%xmm0, %xmm6
	maxsd	%xmm6, %xmm3
	movsd	%xmm3, R_SR(%rbp)

	movq	ARG_HYBRID(%rbp), %rax
	testq	%rax, %rax
	jz	.Lwave_nonhybrid
	movq	(%r14,%r9,8), %rax
	orq	8(%r14,%r9,8), %rax
	testq	%rax, %rax
	jz	.Lwave_nonhybrid

	/* Hybrid HLL solver at flagged shocks. */
	movsd	R_SL(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	ja	.Lcopy_left
	movsd	R_SR(%rbp), %xmm0
	ucomisd	%xmm1, %xmm0
	jb	.Lcopy_right
	jmp	.Lhll

.Lwave_nonhybrid:
	movsd	R_SL(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jae	.Lcopy_left
	movsd	R_SR(%rbp), %xmm0
	ucomisd	%xmm1, %xmm0
	jb	.Lcopy_right
	jmp	.Lhllc

.Lhll:
	movsd	R_SR(%rbp), %xmm0
	subsd	R_SL(%rbp), %xmm0
	movsd	%xmm0, R_D(%rbp)
	movsd	R_SR(%rbp), %xmm0
	mulsd	R_SL(%rbp), %xmm0
	movsd	%xmm0, R_K(%rbp)	/* SR*SL */

	xorl	%eax, %eax
.Lhll_loop:
	movsd	R_SR(%rbp), %xmm0
	mulsd	LOC_F_L(%rbp,%rax,8), %xmm0
	movsd	R_SL(%rbp), %xmm1
	mulsd	LOC_F_R(%rbp,%rax,8), %xmm1
	subsd	%xmm1, %xmm0

	movsd	LOC_U_R(%rbp,%rax,8), %xmm2
	subsd	LOC_U_L(%rbp,%rax,8), %xmm2
	mulsd	R_K(%rbp), %xmm2
	addsd	%xmm2, %xmm0
	divsd	R_D(%rbp), %xmm0
	movsd	%xmm0, (%r8,%rax,8)

	incq	%rax
	cmpq	$5, %rax
	jb	.Lhll_loop
	jmp	.Lviscosity

.Lhllc:
	/* mL = rhoL*(SL-uL), mR = rhoR*(SR-uR). */
	movsd	R_SL(%rbp), %xmm0
	subsd	8(%r10), %xmm0
	mulsd	0(%r10), %xmm0
	movsd	%xmm0, R_ML(%rbp)

	movsd	R_SR(%rbp), %xmm0
	subsd	8(%r11), %xmm0
	mulsd	0(%r11), %xmm0
	movsd	%xmm0, R_MR(%rbp)

	/* Contact speed qs. */
	movsd	R_MR(%rbp), %xmm0
	mulsd	8(%r11), %xmm0
	movsd	R_ML(%rbp), %xmm1
	mulsd	8(%r10), %xmm1
	subsd	%xmm1, %xmm0
	addsd	32(%r10), %xmm0
	subsd	32(%r11), %xmm0
	movsd	R_MR(%rbp), %xmm1
	subsd	R_ML(%rbp), %xmm1
	divsd	%xmm1, %xmm0
	movsd	%xmm0, R_QS(%rbp)

	/* Star pressure ps. */
	movsd	R_ML(%rbp), %xmm0
	movsd	R_QS(%rbp), %xmm1
	subsd	8(%r10), %xmm1
	mulsd	%xmm1, %xmm0
	addsd	32(%r10), %xmm0
	movsd	%xmm0, R_PS(%rbp)

	movsd	R_QS(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jae	.Lhllc_left
	jmp	.Lhllc_right

.Lhllc_left:
	movq	%r10, %rsi
	leaq	LOC_U_L(%rbp), %rdi
	leaq	LOC_F_L(%rbp), %rdx
	movsd	R_SL(%rbp), %xmm0
	jmp	.Lhllc_selected

.Lhllc_right:
	movq	%r11, %rsi
	leaq	LOC_U_R(%rbp), %rdi
	leaq	LOC_F_R(%rbp), %rdx
	movsd	R_SR(%rbp), %xmm0

.Lhllc_selected:
	movsd	%xmm0, R_S(%rbp)
	subsd	8(%rsi), %xmm0
	movsd	%xmm0, R_K(%rbp)	/* k = S-u */

	movsd	R_S(%rbp), %xmm0
	subsd	R_QS(%rbp), %xmm0
	movsd	%xmm0, R_D(%rbp)	/* d = S-qs */

	/* rhostar = rho*k/d. */
	movsd	0(%rsi), %xmm0
	mulsd	R_K(%rbp), %xmm0
	divsd	R_D(%rbp), %xmm0
	movsd	%xmm0, R_RSTAR(%rbp)

	leaq	LOC_U_STAR(%rbp), %rcx
	movsd	%xmm0, 0(%rcx)

	mulsd	R_QS(%rbp), %xmm0
	movsd	%xmm0, 8(%rcx)

	movsd	R_RSTAR(%rbp), %xmm0
	mulsd	16(%rsi), %xmm0
	movsd	%xmm0, 16(%rcx)

	movsd	R_RSTAR(%rbp), %xmm0
	mulsd	24(%rsi), %xmm0
	movsd	%xmm0, 24(%rcx)

	/* Star energy. */
	movsd	32(%rdi), %xmm0
	mulsd	R_K(%rbp), %xmm0
	movsd	R_PS(%rbp), %xmm1
	mulsd	R_QS(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	32(%rsi), %xmm1
	mulsd	8(%rsi), %xmm1
	subsd	%xmm1, %xmm0
	divsd	R_D(%rbp), %xmm0
	movsd	%xmm0, 32(%rcx)

	/* flux = physical flux + S*(star-conserved). */
	xorl	%eax, %eax
.Lhllc_flux_loop:
	movsd	(%rcx,%rax,8), %xmm0
	subsd	(%rdi,%rax,8), %xmm0
	mulsd	R_S(%rbp), %xmm0
	addsd	(%rdx,%rax,8), %xmm0
	movsd	%xmm0, (%r8,%rax,8)
	incq	%rax
	cmpq	$5, %rax
	jb	.Lhllc_flux_loop
	jmp	.Lviscosity

.Lcopy_left:
	leaq	LOC_F_L(%rbp), %rsi
	jmp	.Lcopy_flux

.Lcopy_right:
	leaq	LOC_F_R(%rbp), %rsi

.Lcopy_flux:
	xorl	%eax, %eax
.Lcopy_loop:
	movsd	(%rsi,%rax,8), %xmm0
	movsd	%xmm0, (%r8,%rax,8)
	incq	%rax
	cmpq	$5, %rax
	jb	.Lcopy_loop
	jmp	.Lviscosity

.Lzero_flux:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, 0(%r8)
	movsd	%xmm0, 8(%r8)
	movsd	%xmm0, 16(%r8)
	movsd	%xmm0, 24(%r8)
	movsd	%xmm0, 32(%r8)

.Lviscosity:
	movsd	ARG_CVISC(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	je	.Lface_done

	/* rsi points to original primitive cell A=f-1; B=A+1. */
	leaq	2(%r9), %rax
	imulq	$56, %rax, %rax
	leaq	(%r13,%rax), %rsi

	/* nu = cvisc * max(uA-uB,0). */
	movsd	8(%rsi), %xmm0
	subsd	64(%rsi), %xmm0
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0
	mulsd	ARG_CVISC(%rbp), %xmm0
	movsd	%xmm0, R_NU(%rbp)

	leaq	LOC_U_L(%rbp), %rdi
	BUILD_U %rsi, %rdi
	addq	$56, %rsi
	leaq	LOC_U_R(%rbp), %rdi
	BUILD_U %rsi, %rdi

	leaq	LOC_U_L(%rbp), %rsi
	leaq	LOC_U_R(%rbp), %rdi
	xorl	%eax, %eax
.Lvisc_loop:
	movsd	(%rsi,%rax,8), %xmm0
	subsd	(%rdi,%rax,8), %xmm0
	mulsd	R_NU(%rbp), %xmm0
	addsd	(%r8,%rax,8), %xmm0
	movsd	%xmm0, (%r8,%rax,8)
	incq	%rax
	cmpq	$5, %rax
	jb	.Lvisc_loop

.Lface_done:
	incq	%r9
	cmpq	%r12, %r9
	jle	.Lface_loop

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
	.p2align	3
.LC_ONE:	.double	1.0
.LC_TWO:	.double	2.0
.LC_THREE:	.double	3.0
.LC_FOUR:	.double	4.0
.LC_FIVE:	.double	5.0
.LC_SIX:	.double	6.0
.LC_SEVEN:	.double	7.0
.LC_ELEVEN:	.double	11.0
.LC_HALF:	.double	0.5
.LC_QUARTER:	.double	0.25
.LC_13_12:	.double	1.0833333333333333333333333333333333
.LC_085:	.double	0.85
.LC_075:	.double	0.75
.LC_010:	.double	0.10
.LC_050:	.double	0.50
.LC_01:	.double	0.1
.LC_06:	.double	0.6
.LC_03:	.double	0.3
.LC_EPS:	.double	1.0e-36
.LC_BDEN:	.double	1.0e-99

	.p2align	4
.LC_ABS:
	.long	0xffffffff
	.long	0x7fffffff
	.long	0
	.long	0

	.section	.note.GNU-stack,"",@progbits
