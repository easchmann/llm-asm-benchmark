	.equ	L_N,          -48
	.equ	L_Q,          -56
	.equ	L_SHOCK,      -64
	.equ	L_HYBRID,     -72
	.equ	L_FLUXBASE,   -80
	.equ	L_TINY,       -88
	.equ	L_SMALLDENS,  -96
	.equ	L_SMALLPRES, -104
	.equ	L_CVISC,     -112
	.equ	L_FLAT,      -120
	.equ	L_LEFT,      -128
	.equ	L_RIGHT,     -136
	.equ	L_M,         -144
	.equ	L_COUNT,     -152

	.equ	L_S2,        -160
	.equ	L_R1,        -168
	.equ	L_R2,        -176
	.equ	L_R3,        -184
	.equ	L_LL1,       -192
	.equ	L_LL2,       -200
	.equ	L_LL3,       -208
	.equ	L_B1,        -216
	.equ	L_B2,        -224
	.equ	L_B3,        -232
	.equ	L_TAU,       -240
	.equ	L_WR1,       -248
	.equ	L_WR2,       -256
	.equ	L_WR3,       -264
	.equ	L_WL1,       -272
	.equ	L_WL2,       -280
	.equ	L_WL3,       -288

	.equ	L_UL,        -336
	.equ	L_UR,        -376
	.equ	L_FL,        -416
	.equ	L_FR,        -456
	.equ	L_SL,        -464
	.equ	L_SR,        -472
	.equ	L_LM,        -480
	.equ	L_RM,        -488
	.equ	L_QS,        -496
	.equ	L_PS,        -504
	.equ	L_SS,        -512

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
	subq	$512, %rsp

	movq	%rdi, L_N(%rbp)
	movq	%rsi, L_Q(%rbp)
	movq	%rdx, L_SHOCK(%rbp)
	movq	%rcx, L_HYBRID(%rbp)
	movq	%r8,  L_FLUXBASE(%rbp)
	movsd	%xmm0, L_TINY(%rbp)
	movsd	%xmm1, L_SMALLDENS(%rbp)
	movsd	%xmm2, L_SMALLPRES(%rbp)
	movsd	%xmm3, L_CVISC(%rbp)

	/*
	 * Allocate flat[n+2], left[n+2][7], and right[n+2][7].
	 * The total size is 120*(n+2) bytes.
	 */
	leaq	2(%rdi), %rax
	movq	%rax, L_M(%rbp)
	imulq	$120, %rax, %rax
	addq	$15, %rax
	andq	$-16, %rax
	subq	%rax, %rsp

	movq	%rsp, L_FLAT(%rbp)
	movq	L_M(%rbp), %rcx
	leaq	(%rsp,%rcx,8), %rdx
	movq	%rdx, L_LEFT(%rbp)
	imulq	$56, %rcx, %rcx
	addq	%rcx, %rdx
	movq	%rdx, L_RIGHT(%rbp)

	/* Step 1: flattening coefficients, cells -1 through n. */
	movq	L_Q(%rbp), %r12
	addq	$112, %r12
	movq	L_FLAT(%rbp), %r13
	movq	L_M(%rbp), %rbx

.Lflat_loop:
	/* d1 = |p[c+1]-p[c-1]| */
	movsd	88(%r12), %xmm0
	subsd	-24(%r12), %xmm0
	andpd	C_ABS(%rip), %xmm0
	movsd	%xmm0, %xmm4

	/* d2 = |p[c+2]-p[c-2]| */
	movsd	144(%r12), %xmm0
	subsd	-80(%r12), %xmm0
	andpd	C_ABS(%rip), %xmm0
	maxsd	C_DENOM(%rip), %xmm0

	/* b = d1/max(d2,1e-99), kept in xmm3. */
	movsd	%xmm4, %xmm3
	divsd	%xmm0, %xmm3

	/* z = d1/(gamma[c]*p[c]), kept in xmm5. */
	movsd	40(%r12), %xmm0
	mulsd	32(%r12), %xmm0
	movsd	%xmm4, %xmm5
	divsd	%xmm0, %xmm5

	/* a = max(0,min(1,(0.85-b)/0.10)), kept in xmm6. */
	movsd	C_085(%rip), %xmm0
	subsd	%xmm3, %xmm0
	divsd	C_010(%rip), %xmm0
	minsd	C_ONE(%rip), %xmm0
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, %xmm6

	/* g defaults to one. */
	movsd	C_ONE(%rip), %xmm0
	movsd	64(%r12), %xmm1
	ucomisd	8(%r12), %xmm1
	jae	.Lflat_min

	/* Compressive case: g=max(a,min(1,(0.75-z)/0.50)). */
	movsd	C_075(%rip), %xmm1
	subsd	%xmm5, %xmm1
	divsd	C_HALF(%rip), %xmm1
	minsd	C_ONE(%rip), %xmm1
	maxsd	%xmm6, %xmm1
	movsd	%xmm1, %xmm0

.Lflat_min:
	minsd	C_ONE(%rip), %xmm0
	movsd	%xmm0, 0(%r13)
	addq	$56, %r12
	addq	$8, %r13
	decq	%rbx
	jnz	.Lflat_loop

	/* Step 2: fifth-order reconstructions and flattening. */
	movq	L_Q(%rbp), %r12
	addq	$112, %r12
	movq	L_FLAT(%rbp), %r13
	movq	L_LEFT(%rbp), %r14
	movq	L_RIGHT(%rbp), %r15
	movq	L_M(%rbp), %rbx

.Lstate_cell_loop:
	xorl	%r10d, %r10d

.Lstate_var_loop:
	/* s0,s1,s2,s3,s4 in xmm0 through xmm4. */
	movsd	-112(%r12,%r10), %xmm0
	movsd	-56(%r12,%r10), %xmm1
	movsd	0(%r12,%r10), %xmm2
	movsd	56(%r12,%r10), %xmm3
	movsd	112(%r12,%r10), %xmm4
	movsd	%xmm2, L_S2(%rbp)

	/* R1 = (2*s0 - 7*s1 + 11*s2)/6. */
	movsd	%xmm0, %xmm5
	addsd	%xmm0, %xmm5
	movsd	%xmm1, %xmm6
	mulsd	C_SEVEN(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movsd	%xmm2, %xmm6
	mulsd	C_ELEVEN(%rip), %xmm6
	addsd	%xmm6, %xmm5
	mulsd	C_SIXTH(%rip), %xmm5
	movsd	%xmm5, L_R1(%rbp)

	/* R2 = (-s1 + 5*s2 + 2*s3)/6. */
	movsd	%xmm2, %xmm5
	mulsd	C_FIVE(%rip), %xmm5
	subsd	%xmm1, %xmm5
	movsd	%xmm3, %xmm6
	addsd	%xmm3, %xmm6
	addsd	%xmm6, %xmm5
	mulsd	C_SIXTH(%rip), %xmm5
	movsd	%xmm5, L_R2(%rbp)

	/* R3 = (2*s2 + 5*s3 - s4)/6. */
	movsd	%xmm2, %xmm5
	addsd	%xmm2, %xmm5
	movsd	%xmm3, %xmm6
	mulsd	C_FIVE(%rip), %xmm6
	addsd	%xmm6, %xmm5
	subsd	%xmm4, %xmm5
	mulsd	C_SIXTH(%rip), %xmm5
	movsd	%xmm5, L_R3(%rbp)

	/* L1 = (-s0 + 5*s1 + 2*s2)/6. */
	movsd	%xmm1, %xmm5
	mulsd	C_FIVE(%rip), %xmm5
	subsd	%xmm0, %xmm5
	movsd	%xmm2, %xmm6
	addsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm5
	mulsd	C_SIXTH(%rip), %xmm5
	movsd	%xmm5, L_LL1(%rbp)

	/* L2 = (2*s1 + 5*s2 - s3)/6. */
	movsd	%xmm1, %xmm5
	addsd	%xmm1, %xmm5
	movsd	%xmm2, %xmm6
	mulsd	C_FIVE(%rip), %xmm6
	addsd	%xmm6, %xmm5
	subsd	%xmm3, %xmm5
	mulsd	C_SIXTH(%rip), %xmm5
	movsd	%xmm5, L_LL2(%rbp)

	/* L3 = (11*s2 - 7*s3 + 2*s4)/6. */
	movsd	%xmm2, %xmm5
	mulsd	C_ELEVEN(%rip), %xmm5
	movsd	%xmm3, %xmm6
	mulsd	C_SEVEN(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movsd	%xmm4, %xmm6
	addsd	%xmm4, %xmm6
	addsd	%xmm6, %xmm5
	mulsd	C_SIXTH(%rip), %xmm5
	movsd	%xmm5, L_LL3(%rbp)

	/* b1. */
	movsd	%xmm0, %xmm5
	movsd	%xmm1, %xmm6
	addsd	%xmm6, %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm2, %xmm5
	mulsd	%xmm5, %xmm5
	mulsd	C_13_12(%rip), %xmm5

	movsd	%xmm0, %xmm7
	movsd	%xmm1, %xmm6
	mulsd	C_FOUR(%rip), %xmm6
	subsd	%xmm6, %xmm7
	movsd	%xmm2, %xmm6
	mulsd	C_THREE(%rip), %xmm6
	addsd	%xmm6, %xmm7
	mulsd	%xmm7, %xmm7
	mulsd	C_QUARTER(%rip), %xmm7
	addsd	%xmm7, %xmm5
	movsd	%xmm5, L_B1(%rbp)

	/* b2. */
	movsd	%xmm1, %xmm5
	movsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm3, %xmm5
	mulsd	%xmm5, %xmm5
	mulsd	C_13_12(%rip), %xmm5

	movsd	%xmm1, %xmm7
	subsd	%xmm3, %xmm7
	mulsd	%xmm7, %xmm7
	mulsd	C_QUARTER(%rip), %xmm7
	addsd	%xmm7, %xmm5
	movsd	%xmm5, L_B2(%rbp)

	/* b3. */
	movsd	%xmm2, %xmm5
	movsd	%xmm3, %xmm6
	addsd	%xmm6, %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm4, %xmm5
	mulsd	%xmm5, %xmm5
	mulsd	C_13_12(%rip), %xmm5

	movsd	%xmm2, %xmm7
	mulsd	C_THREE(%rip), %xmm7
	movsd	%xmm3, %xmm6
	mulsd	C_FOUR(%rip), %xmm6
	subsd	%xmm6, %xmm7
	addsd	%xmm4, %xmm7
	mulsd	%xmm7, %xmm7
	mulsd	C_QUARTER(%rip), %xmm7
	addsd	%xmm7, %xmm5
	movsd	%xmm5, L_B3(%rbp)

	/* tau = |b1-b3|. */
	movsd	L_B1(%rbp), %xmm0
	subsd	L_B3(%rbp), %xmm0
	andpd	C_ABS(%rip), %xmm0
	movsd	%xmm0, L_TAU(%rbp)

	/* c1 and the first right/left weights. */
	movsd	L_B1(%rbp), %xmm1
	addsd	C_EPS(%rip), %xmm1
	divsd	%xmm1, %xmm0
	addsd	C_ONE(%rip), %xmm0
	movsd	%xmm0, %xmm1
	mulsd	C_010(%rip), %xmm1
	movsd	%xmm1, L_WR1(%rbp)
	mulsd	C_03(%rip), %xmm0
	movsd	%xmm0, L_WL1(%rbp)

	/* c2 and the second weights. */
	movsd	L_TAU(%rbp), %xmm0
	movsd	L_B2(%rbp), %xmm1
	addsd	C_EPS(%rip), %xmm1
	divsd	%xmm1, %xmm0
	addsd	C_ONE(%rip), %xmm0
	movsd	%xmm0, %xmm1
	mulsd	C_06(%rip), %xmm1
	movsd	%xmm1, L_WR2(%rbp)
	mulsd	C_06(%rip), %xmm0
	movsd	%xmm0, L_WL2(%rbp)

	/* c3 and the third weights. */
	movsd	L_TAU(%rbp), %xmm0
	movsd	L_B3(%rbp), %xmm1
	addsd	C_EPS(%rip), %xmm1
	divsd	%xmm1, %xmm0
	addsd	C_ONE(%rip), %xmm0
	movsd	%xmm0, %xmm1
	mulsd	C_03(%rip), %xmm1
	movsd	%xmm1, L_WR3(%rbp)
	mulsd	C_010(%rip), %xmm0
	movsd	%xmm0, L_WL3(%rbp)

	/* Normalized right reconstruction. */
	movsd	L_WR1(%rbp), %xmm3
	addsd	L_WR2(%rbp), %xmm3
	addsd	L_WR3(%rbp), %xmm3
	movsd	L_WR1(%rbp), %xmm0
	mulsd	L_R1(%rbp), %xmm0
	movsd	L_WR2(%rbp), %xmm1
	mulsd	L_R2(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	L_WR3(%rbp), %xmm1
	mulsd	L_R3(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	divsd	%xmm3, %xmm0
	movsd	%xmm0, L_R1(%rbp)

	/* Normalized left reconstruction. */
	movsd	L_WL1(%rbp), %xmm3
	addsd	L_WL2(%rbp), %xmm3
	addsd	L_WL3(%rbp), %xmm3
	movsd	L_WL1(%rbp), %xmm0
	mulsd	L_LL1(%rbp), %xmm0
	movsd	L_WL2(%rbp), %xmm1
	mulsd	L_LL2(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	L_WL3(%rbp), %xmm1
	mulsd	L_LL3(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	divsd	%xmm3, %xmm0
	movsd	%xmm0, L_LL1(%rbp)

	/* l/r = s2 + flat*(l/r-s2). */
	movsd	0(%r13), %xmm4
	movsd	L_S2(%rbp), %xmm2

	movsd	L_R1(%rbp), %xmm0
	subsd	%xmm2, %xmm0
	mulsd	%xmm4, %xmm0
	addsd	%xmm2, %xmm0

	movsd	L_LL1(%rbp), %xmm1
	subsd	%xmm2, %xmm1
	mulsd	%xmm4, %xmm1
	addsd	%xmm2, %xmm1

	/* Monotone fallback if (r-s2)*(s2-l) <= 0. */
	movsd	%xmm0, %xmm3
	subsd	%xmm2, %xmm3
	movsd	%xmm2, %xmm5
	subsd	%xmm1, %xmm5
	mulsd	%xmm5, %xmm3
	xorpd	%xmm6, %xmm6
	ucomisd	%xmm6, %xmm3
	jbe	.Lstate_limit

	/* r10 is the byte offset of the current variable. */
	movsd	%xmm1, 0(%r14,%r10)
	movsd	%xmm0, 0(%r15,%r10)
	jmp	.Lstate_next_var

.Lstate_limit:
	movsd	%xmm2, 0(%r14,%r10)
	movsd	%xmm2, 0(%r15,%r10)

.Lstate_next_var:
	addq	$8, %r10
	cmpq	$56, %r10
	jne	.Lstate_var_loop

	/* Density and pressure floors for both states. */
	movsd	0(%r14), %xmm0
	maxsd	L_SMALLDENS(%rbp), %xmm0
	movsd	%xmm0, 0(%r14)
	movsd	0(%r15), %xmm0
	maxsd	L_SMALLDENS(%rbp), %xmm0
	movsd	%xmm0, 0(%r15)

	movsd	32(%r14), %xmm0
	maxsd	L_SMALLPRES(%rbp), %xmm0
	movsd	%xmm0, 32(%r14)
	movsd	32(%r15), %xmm0
	maxsd	L_SMALLPRES(%rbp), %xmm0
	movsd	%xmm0, 32(%r15)

	addq	$56, %r12
	addq	$8, %r13
	addq	$56, %r14
	addq	$56, %r15
	decq	%rbx
	jnz	.Lstate_cell_loop

	/* Steps 3 and 4: Riemann fluxes and artificial viscosity. */
	movq	L_RIGHT(%rbp), %r12
	movq	L_LEFT(%rbp), %r13
	addq	$56, %r13
	movq	L_SHOCK(%rbp), %r14
	movq	L_FLUXBASE(%rbp), %r15
	movq	L_Q(%rbp), %rbx
	addq	$112, %rbx
	movq	L_N(%rbp), %rax
	incq	%rax
	movq	%rax, L_COUNT(%rbp)

.Lface_loop:
	/* The low-state test is equivalent to testing the minimum. */
	movsd	0(%r12), %xmm0
	ucomisd	L_TINY(%rbp), %xmm0
	jb	.Lzero_flux
	movsd	0(%r13), %xmm0
	ucomisd	L_TINY(%rbp), %xmm0
	jb	.Lzero_flux
	movsd	32(%r12), %xmm0
	ucomisd	L_TINY(%rbp), %xmm0
	jb	.Lzero_flux
	movsd	32(%r13), %xmm0
	ucomisd	L_TINY(%rbp), %xmm0
	jb	.Lzero_flux

	/* Sound speeds. */
	movsd	32(%r12), %xmm0
	mulsd	40(%r12), %xmm0
	divsd	0(%r12), %xmm0
	sqrtsd	%xmm0, %xmm0

	movsd	32(%r13), %xmm1
	mulsd	40(%r13), %xmm1
	divsd	0(%r13), %xmm1
	sqrtsd	%xmm1, %xmm1

	/* SL = min(uL-cL,uR-cR). */
	movsd	8(%r12), %xmm2
	subsd	%xmm0, %xmm2
	movsd	8(%r13), %xmm3
	subsd	%xmm1, %xmm3
	movsd	%xmm2, %xmm4
	minsd	%xmm3, %xmm4
	movsd	%xmm4, L_SL(%rbp)

	/* SR = max(uL+cL,uR+cR). */
	movsd	8(%r12), %xmm2
	addsd	%xmm0, %xmm2
	movsd	8(%r13), %xmm3
	addsd	%xmm1, %xmm3
	maxsd	%xmm3, %xmm2
	movsd	%xmm2, L_SR(%rbp)

	/* Conserved variables and physical flux for the left state. */
	movsd	0(%r12), %xmm0
	movsd	8(%r12), %xmm1
	movsd	%xmm0, L_UL(%rbp)

	movsd	%xmm0, %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, L_UL+8(%rbp)

	movsd	16(%r12), %xmm3
	mulsd	%xmm0, %xmm3
	movsd	%xmm3, L_UL+16(%rbp)

	movsd	24(%r12), %xmm3
	mulsd	%xmm0, %xmm3
	movsd	%xmm3, L_UL+24(%rbp)

	movsd	%xmm1, %xmm2
	mulsd	%xmm1, %xmm2
	movsd	16(%r12), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	movsd	24(%r12), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	mulsd	%xmm0, %xmm2
	mulsd	C_HALF(%rip), %xmm2
	addsd	48(%r12), %xmm2
	movsd	%xmm2, L_UL+32(%rbp)

	movsd	L_UL+8(%rbp), %xmm2
	movsd	%xmm2, L_FL(%rbp)
	mulsd	%xmm1, %xmm2
	addsd	32(%r12), %xmm2
	movsd	%xmm2, L_FL+8(%rbp)

	movsd	L_UL+16(%rbp), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, L_FL+16(%rbp)

	movsd	L_UL+24(%rbp), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, L_FL+24(%rbp)

	movsd	L_UL+32(%rbp), %xmm2
	addsd	32(%r12), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, L_FL+32(%rbp)

	/* Conserved variables and physical flux for the right state. */
	movsd	0(%r13), %xmm0
	movsd	8(%r13), %xmm1
	movsd	%xmm0, L_UR(%rbp)

	movsd	%xmm0, %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, L_UR+8(%rbp)

	movsd	16(%r13), %xmm3
	mulsd	%xmm0, %xmm3
	movsd	%xmm3, L_UR+16(%rbp)

	movsd	24(%r13), %xmm3
	mulsd	%xmm0, %xmm3
	movsd	%xmm3, L_UR+24(%rbp)

	movsd	%xmm1, %xmm2
	mulsd	%xmm1, %xmm2
	movsd	16(%r13), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	movsd	24(%r13), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	mulsd	%xmm0, %xmm2
	mulsd	C_HALF(%rip), %xmm2
	addsd	48(%r13), %xmm2
	movsd	%xmm2, L_UR+32(%rbp)

	movsd	L_UR+8(%rbp), %xmm2
	movsd	%xmm2, L_FR(%rbp)
	mulsd	%xmm1, %xmm2
	addsd	32(%r13), %xmm2
	movsd	%xmm2, L_FR+8(%rbp)

	movsd	L_UR+16(%rbp), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, L_FR+16(%rbp)

	movsd	L_UR+24(%rbp), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, L_FR+24(%rbp)

	movsd	L_UR+32(%rbp), %xmm2
	addsd	32(%r13), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, L_FR+32(%rbp)

	/* Select hybrid HLL or regular HLLC. */
	movq	L_HYBRID(%rbp), %rax
	testq	%rax, %rax
	jz	.Lregular_solver
	movq	0(%r14), %rax
	orq	8(%r14), %rax
	jz	.Lregular_solver

	movsd	L_SL(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	ja	.Lcopy_fl
	movsd	L_SR(%rbp), %xmm0
	ucomisd	%xmm1, %xmm0
	jb	.Lcopy_fr
	jmp	.Lhll_flux

.Lregular_solver:
	movsd	L_SL(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jae	.Lcopy_fl
	movsd	L_SR(%rbp), %xmm0
	ucomisd	%xmm1, %xmm0
	jb	.Lcopy_fr
	jmp	.Lhllc_flux

.Lcopy_fl:
	movups	L_FL(%rbp), %xmm0
	movups	%xmm0, 0(%r15)
	movups	L_FL+16(%rbp), %xmm0
	movups	%xmm0, 16(%r15)
	movsd	L_FL+32(%rbp), %xmm0
	movsd	%xmm0, 32(%r15)
	jmp	.Lviscosity

.Lcopy_fr:
	movups	L_FR(%rbp), %xmm0
	movups	%xmm0, 0(%r15)
	movups	L_FR+16(%rbp), %xmm0
	movups	%xmm0, 16(%r15)
	movsd	L_FR+32(%rbp), %xmm0
	movsd	%xmm0, 32(%r15)
	jmp	.Lviscosity

.Lzero_flux:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, 0(%r15)
	movsd	%xmm0, 8(%r15)
	movsd	%xmm0, 16(%r15)
	movsd	%xmm0, 24(%r15)
	movsd	%xmm0, 32(%r15)
	jmp	.Lviscosity

.Lhll_flux:
	xorl	%ecx, %ecx
.Lhll_component_loop:
	movsd	L_SR(%rbp), %xmm0
	mulsd	L_FL(%rbp,%rcx), %xmm0
	movsd	L_SL(%rbp), %xmm1
	mulsd	L_FR(%rbp,%rcx), %xmm1
	subsd	%xmm1, %xmm0

	movsd	L_SR(%rbp), %xmm1
	mulsd	L_SL(%rbp), %xmm1
	movsd	L_UR(%rbp,%rcx), %xmm2
	subsd	L_UL(%rbp,%rcx), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	movsd	L_SR(%rbp), %xmm1
	subsd	L_SL(%rbp), %xmm1
	divsd	%xmm1, %xmm0
	movsd	%xmm0, 0(%r15,%rcx)
	addq	$8, %rcx
	cmpq	$40, %rcx
	jne	.Lhll_component_loop
	jmp	.Lviscosity

.Lhllc_flux:
	/* lm and rm. */
	movsd	L_SL(%rbp), %xmm0
	subsd	8(%r12), %xmm0
	mulsd	0(%r12), %xmm0
	movsd	%xmm0, L_LM(%rbp)

	movsd	L_SR(%rbp), %xmm0
	subsd	8(%r13), %xmm0
	mulsd	0(%r13), %xmm0
	movsd	%xmm0, L_RM(%rbp)

	/* Star-region velocity. */
	movsd	L_RM(%rbp), %xmm0
	mulsd	8(%r13), %xmm0
	movsd	L_LM(%rbp), %xmm1
	mulsd	8(%r12), %xmm1
	subsd	%xmm1, %xmm0
	addsd	32(%r12), %xmm0
	subsd	32(%r13), %xmm0
	movsd	L_RM(%rbp), %xmm1
	subsd	L_LM(%rbp), %xmm1
	divsd	%xmm1, %xmm0
	movsd	%xmm0, L_QS(%rbp)

	/* Star-region pressure. */
	subsd	8(%r12), %xmm0
	mulsd	L_LM(%rbp), %xmm0
	addsd	32(%r12), %xmm0
	movsd	%xmm0, L_PS(%rbp)

	/* Select the side of the contact. */
	movsd	L_QS(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jb	.Lhllc_right

	movq	%r12, %r8
	leaq	L_UL(%rbp), %r9
	leaq	L_FL(%rbp), %r10
	movsd	L_SL(%rbp), %xmm0
	movsd	%xmm0, L_SS(%rbp)
	jmp	.Lhllc_common

.Lhllc_right:
	movq	%r13, %r8
	leaq	L_UR(%rbp), %r9
	leaq	L_FR(%rbp), %r10
	movsd	L_SR(%rbp), %xmm0
	movsd	%xmm0, L_SS(%rbp)

.Lhllc_common:
	/* xmm0=nk, xmm1=dk, xmm2=nk/dk, xmm3=Us[0]. */
	movsd	L_SS(%rbp), %xmm0
	subsd	8(%r8), %xmm0
	movsd	L_SS(%rbp), %xmm1
	subsd	L_QS(%rbp), %xmm1
	movsd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2
	movsd	0(%r8), %xmm3
	mulsd	%xmm2, %xmm3

	/* Mass. */
	movsd	%xmm3, %xmm4
	subsd	0(%r9), %xmm4
	mulsd	L_SS(%rbp), %xmm4
	addsd	0(%r10), %xmm4
	movsd	%xmm4, 0(%r15)

	/* X momentum. */
	movsd	%xmm3, %xmm4
	mulsd	L_QS(%rbp), %xmm4
	subsd	8(%r9), %xmm4
	mulsd	L_SS(%rbp), %xmm4
	addsd	8(%r10), %xmm4
	movsd	%xmm4, 8(%r15)

	/* Y momentum. */
	movsd	16(%r9), %xmm4
	mulsd	%xmm2, %xmm4
	subsd	16(%r9), %xmm4
	mulsd	L_SS(%rbp), %xmm4
	addsd	16(%r10), %xmm4
	movsd	%xmm4, 16(%r15)

	/* Z momentum. */
	movsd	24(%r9), %xmm4
	mulsd	%xmm2, %xmm4
	subsd	24(%r9), %xmm4
	mulsd	L_SS(%rbp), %xmm4
	addsd	24(%r10), %xmm4
	movsd	%xmm4, 24(%r15)

	/* Energy. */
	movsd	32(%r9), %xmm4
	mulsd	%xmm0, %xmm4
	movsd	L_PS(%rbp), %xmm5
	mulsd	L_QS(%rbp), %xmm5
	addsd	%xmm5, %xmm4
	movsd	32(%r8), %xmm5
	mulsd	8(%r8), %xmm5
	subsd	%xmm5, %xmm4
	divsd	%xmm1, %xmm4
	subsd	32(%r9), %xmm4
	mulsd	L_SS(%rbp), %xmm4
	addsd	32(%r10), %xmm4
	movsd	%xmm4, 32(%r15)

.Lviscosity:
	xorpd	%xmm0, %xmm0
	movsd	L_CVISC(%rbp), %xmm1
	ucomisd	%xmm0, %xmm1
	je	.Lface_done

	/* nu = cvisc*max(uA-uB,0), retained in xmm7. */
	movsd	8(%rbx), %xmm0
	subsd	64(%rbx), %xmm0
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0
	mulsd	L_CVISC(%rbp), %xmm0
	movsd	%xmm0, %xmm7

	/* Mass contribution. */
	movsd	0(%rbx), %xmm0
	subsd	56(%rbx), %xmm0
	mulsd	%xmm7, %xmm0
	addsd	0(%r15), %xmm0
	movsd	%xmm0, 0(%r15)

	/* X-momentum contribution. */
	movsd	0(%rbx), %xmm0
	mulsd	8(%rbx), %xmm0
	movsd	56(%rbx), %xmm1
	mulsd	64(%rbx), %xmm1
	subsd	%xmm1, %xmm0
	mulsd	%xmm7, %xmm0
	addsd	8(%r15), %xmm0
	movsd	%xmm0, 8(%r15)

	/* Y-momentum contribution. */
	movsd	0(%rbx), %xmm0
	mulsd	16(%rbx), %xmm0
	movsd	56(%rbx), %xmm1
	mulsd	72(%rbx), %xmm1
	subsd	%xmm1, %xmm0
	mulsd	%xmm7, %xmm0
	addsd	16(%r15), %xmm0
	movsd	%xmm0, 16(%r15)

	/* Z-momentum contribution. */
	movsd	0(%rbx), %xmm0
	mulsd	24(%rbx), %xmm0
	movsd	56(%rbx), %xmm1
	mulsd	80(%rbx), %xmm1
	subsd	%xmm1, %xmm0
	mulsd	%xmm7, %xmm0
	addsd	24(%r15), %xmm0
	movsd	%xmm0, 24(%r15)

	/* Conserved-energy contribution: first C_A[4]. */
	movsd	8(%rbx), %xmm0
	mulsd	%xmm0, %xmm0
	movsd	16(%rbx), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	24(%rbx), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	mulsd	0(%rbx), %xmm0
	mulsd	C_HALF(%rip), %xmm0
	addsd	48(%rbx), %xmm0

	/* Subtract C_B[4]. */
	movsd	64(%rbx), %xmm1
	mulsd	%xmm1, %xmm1
	movsd	72(%rbx), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	80(%rbx), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	mulsd	56(%rbx), %xmm1
	mulsd	C_HALF(%rip), %xmm1
	addsd	104(%rbx), %xmm1
	subsd	%xmm1, %xmm0

	mulsd	%xmm7, %xmm0
	addsd	32(%r15), %xmm0
	movsd	%xmm0, 32(%r15)

.Lface_done:
	addq	$56, %r12
	addq	$56, %r13
	addq	$8, %r14
	addq	$40, %r15
	addq	$56, %rbx
	decq	L_COUNT(%rbp)
	jnz	.Lface_loop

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
C_ABS:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff

	.p2align	3
C_DENOM:	.double	1.0e-99
C_EPS:		.double	1.0e-36
C_ONE:		.double	1.0
C_HALF:		.double	0.5
C_QUARTER:	.double	0.25
C_SIXTH:	.double	0.1666666666666666666666666666667
C_13_12:	.double	1.0833333333333333333333333333333
C_085:		.double	0.85
C_010:		.double	0.10
C_075:		.double	0.75
C_03:		.double	0.3
C_06:		.double	0.6
C_THREE:	.double	3.0
C_FOUR:		.double	4.0
C_FIVE:		.double	5.0
C_SEVEN:	.double	7.0
C_ELEVEN:	.double	11.0

	.section	.note.GNU-stack,"",@progbits
