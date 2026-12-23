```asm
	.section .rodata
	.p2align 4
.LC_ABS:
	.quad	0x7fffffffffffffff, 0x7fffffffffffffff
.LC_ONE:
	.double	1.0
.LC_HALF:
	.double	0.5
.LC_THREE:
	.double	3.0
.LC_FOUR:
	.double	4.0
.LC_ETA:
	.double	1e-99
.LC_BETA_EPS:
	.double	1e-36
.LC_085:
	.double	0.85
.LC_075:
	.double	0.75
.LC_01:
	.double	0.1
.LC_03:
	.double	0.3
.LC_06:
	.double	0.6
.LC_THIRD:
	.double	0.3333333333333333333333333333333333
.LC_SIXTH:
	.double	0.1666666666666666666666666666666667
.LC_FIVE_SIXTH:
	.double	0.8333333333333333333333333333333333
.LC_SEVEN_SIXTH:
	.double	1.166666666666666666666666666666667
.LC_ELEVEN_SIXTH:
	.double	1.833333333333333333333333333333333
.LC_THIRTEEN_TWELFTH:
	.double	1.083333333333333333333333333333333
.LC_QUARTER:
	.double	0.25

	.equ	L_HYBRID,	-48
	.equ	L_TINY,		-56
	.equ	L_SMALLDENS,	-64
	.equ	L_SMALLPRES,	-72
	.equ	L_CVISC,	-80
	.equ	L_SIDE,		-88
	.equ	L_FLAT,		-96

	.equ	R_QM2,		-104
	.equ	R_QM1,		-112
	.equ	R_Q0,		-120
	.equ	R_Q1,		-128
	.equ	R_Q2,		-136
	.equ	R_BETA1,	-144
	.equ	R_BETA2,	-152
	.equ	R_BETA3,	-160
	.equ	R_TAU,		-168
	.equ	R_T1,		-176
	.equ	R_T2,		-184
	.equ	R_T3,		-192
	.equ	R_WP1,		-200
	.equ	R_W2,		-208
	.equ	R_WP3,		-216
	.equ	R_WM1,		-224
	.equ	R_WM3,		-232
	.equ	R_DENP,		-240
	.equ	R_DENM,		-248
	.equ	R_NP,		-256
	.equ	R_NM,		-264
	.equ	R_RECP,		-272
	.equ	R_RECM,		-280

	.equ	QL_BASE,	-352
	.equ	QL_RHO,		-352
	.equ	QL_U,		-344
	.equ	QL_V,		-336
	.equ	QL_W,		-328
	.equ	QL_P,		-320
	.equ	QL_GAMMA,	-312
	.equ	QL_EPS,		-304

	.equ	QR_BASE,	-416
	.equ	QR_RHO,		-416
	.equ	QR_U,		-408
	.equ	QR_V,		-400
	.equ	QR_W,		-392
	.equ	QR_P,		-384
	.equ	QR_GAMMA,	-376
	.equ	QR_EPS,		-368

	.equ	UL_BASE,	-456
	.equ	UR_BASE,	-496
	.equ	FL_BASE,	-536
	.equ	FR_BASE,	-576
	.equ	USL_BASE,	-616
	.equ	USR_BASE,	-656
	.equ	RF_BASE,	-696

	.equ	L_SL,		-704
	.equ	L_SR,		-712
	.equ	L_QSTAR,	-720
	.equ	L_PSTAR,	-728
	.equ	L_NL,		-736
	.equ	L_NR,		-744
	.equ	L_SPEED,	-752
	.equ	L_NU,		-760
	.equ	L_TMP,		-768
	.equ	L_SRSL,		-776
	.equ	L_DEN,		-784

	.text
	.p2align 4
	.globl	spark_faceflux
	.type	spark_faceflux, @function
spark_faceflux:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$832, %rsp

	movq	%rdi, %r12			/* n */
	leaq	224(%rsi), %r13			/* q cell 0 */
	movq	%rdx, %r14			/* shock */
	movq	%rcx, L_HYBRID(%rbp)
	movsd	%xmm0, L_TINY(%rbp)
	movsd	%xmm1, L_SMALLDENS(%rbp)
	movsd	%xmm2, L_SMALLPRES(%rbp)
	movsd	%xmm3, L_CVISC(%rbp)
	movq	%r8, %r15			/* current output face */

	xorl	%ebx, %ebx			/* face f */

.Lface_loop:
	/*
	 * Reconstruct cell A=f-1 for its plus state, then cell B=f for
	 * its minus state.  Both plus and minus states are formed in each
	 * pass because the monotonicity limiter involves both.
	 */
	movq	$0, L_SIDE(%rbp)

.Lside_begin:
	movq	L_SIDE(%rbp), %rax
	testq	%rax, %rax
	jne	.Lside_right
	leaq	-1(%rbx), %rdx			/* C = A = f-1 */
	leaq	QL_BASE(%rbp), %r11
	jmp	.Lside_setup
.Lside_right:
	movq	%rbx, %rdx			/* C = B = f */
	leaq	QR_BASE(%rbp), %r11

.Lside_setup:
	/* Flattening starts with a pointer to cell C-3. */
	subq	$3, %rdx
	imulq	$56, %rdx, %rdx
	leaq	(%r13,%rdx), %r10
	movsd	.LC_ONE(%rip), %xmm0
	movsd	%xmm0, L_FLAT(%rbp)
	movq	%r10, %rsi
	movl	$3, %ecx

.Lflat_loop:
	/* Delta p_j = abs(p_(j+1)-p_(j-1)). */
	movsd	200(%rsi), %xmm0
	subsd	88(%rsi), %xmm0
	andpd	.LC_ABS(%rip), %xmm0

	/* b_j denominator. */
	movsd	256(%rsi), %xmm1
	subsd	32(%rsi), %xmm1
	andpd	.LC_ABS(%rip), %xmm1
	movsd	.LC_ETA(%rip), %xmm2
	maxsd	%xmm1, %xmm2

	/* b_j. */
	movsd	%xmm0, %xmm3
	divsd	%xmm2, %xmm3

	/* a_j = max(0,min(1,(0.85-b_j)/0.1)). */
	movsd	.LC_085(%rip), %xmm2
	subsd	%xmm3, %xmm2
	divsd	.LC_01(%rip), %xmm2
	xorpd	%xmm3, %xmm3
	maxsd	%xmm3, %xmm2
	movsd	.LC_ONE(%rip), %xmm3
	minsd	%xmm3, %xmm2
	movapd	%xmm2, %xmm6			/* a_j */

	/* Z_j = Delta p_j/(gamma_j p_j). */
	movsd	152(%rsi), %xmm1
	mulsd	144(%rsi), %xmm1
	movsd	%xmm0, %xmm4
	divsd	%xmm1, %xmm4

	/* Pressure-based flattening applies only under compression. */
	movsd	176(%rsi), %xmm5
	ucomisd	64(%rsi), %xmm5
	jb	.Lflat_compress
	jmp	.Lflat_next

.Lflat_compress:
	movsd	.LC_075(%rip), %xmm1
	subsd	%xmm4, %xmm1
	divsd	.LC_HALF(%rip), %xmm1
	movsd	.LC_ONE(%rip), %xmm2
	minsd	%xmm2, %xmm1
	maxsd	%xmm6, %xmm1
	movsd	L_FLAT(%rbp), %xmm2
	minsd	%xmm1, %xmm2
	movsd	%xmm2, L_FLAT(%rbp)

.Lflat_next:
	addq	$56, %rsi
	decl	%ecx
	jnz	.Lflat_loop

	/* Reconstruction stencil starts at cell C-2. */
	addq	$56, %r10
	xorl	%eax, %eax			/* variable byte offset */

.Lrecon_var_loop:
	movsd	0(%r10,%rax), %xmm0
	movsd	%xmm0, R_QM2(%rbp)
	movsd	56(%r10,%rax), %xmm0
	movsd	%xmm0, R_QM1(%rbp)
	movsd	112(%r10,%rax), %xmm0
	movsd	%xmm0, R_Q0(%rbp)
	movsd	168(%r10,%rax), %xmm0
	movsd	%xmm0, R_Q1(%rbp)
	movsd	224(%r10,%rax), %xmm0
	movsd	%xmm0, R_Q2(%rbp)

	/* beta1. */
	movsd	R_QM2(%rbp), %xmm0
	subsd	R_QM1(%rbp), %xmm0
	subsd	R_QM1(%rbp), %xmm0
	addsd	R_Q0(%rbp), %xmm0
	movsd	R_QM1(%rbp), %xmm1
	mulsd	.LC_FOUR(%rip), %xmm1
	movsd	R_QM2(%rbp), %xmm2
	subsd	%xmm1, %xmm2
	movsd	R_Q0(%rbp), %xmm1
	mulsd	.LC_THREE(%rip), %xmm1
	addsd	%xmm1, %xmm2
	mulsd	%xmm0, %xmm0
	mulsd	.LC_THIRTEEN_TWELFTH(%rip), %xmm0
	mulsd	%xmm2, %xmm2
	mulsd	.LC_QUARTER(%rip), %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, R_BETA1(%rbp)

	/* beta2. */
	movsd	R_QM1(%rbp), %xmm0
	subsd	R_Q0(%rbp), %xmm0
	subsd	R_Q0(%rbp), %xmm0
	addsd	R_Q1(%rbp), %xmm0
	movsd	R_QM1(%rbp), %xmm2
	subsd	R_Q1(%rbp), %xmm2
	mulsd	%xmm0, %xmm0
	mulsd	.LC_THIRTEEN_TWELFTH(%rip), %xmm0
	mulsd	%xmm2, %xmm2
	mulsd	.LC_QUARTER(%rip), %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, R_BETA2(%rbp)

	/* beta3. */
	movsd	R_Q0(%rbp), %xmm0
	subsd	R_Q1(%rbp), %xmm0
	subsd	R_Q1(%rbp), %xmm0
	addsd	R_Q2(%rbp), %xmm0
	movsd	R_Q0(%rbp), %xmm2
	mulsd	.LC_THREE(%rip), %xmm2
	movsd	R_Q1(%rbp), %xmm1
	mulsd	.LC_FOUR(%rip), %xmm1
	subsd	%xmm1, %xmm2
	addsd	R_Q2(%rbp), %xmm2
	mulsd	%xmm0, %xmm0
	mulsd	.LC_THIRTEEN_TWELFTH(%rip), %xmm0
	mulsd	%xmm2, %xmm2
	mulsd	.LC_QUARTER(%rip), %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, R_BETA3(%rbp)

	/* tau5 and t_k = 1 + tau5/(beta_k+1e-36). */
	movsd	R_BETA1(%rbp), %xmm0
	subsd	R_BETA3(%rbp), %xmm0
	andpd	.LC_ABS(%rip), %xmm0
	movsd	%xmm0, R_TAU(%rbp)

	movsd	R_BETA1(%rbp), %xmm0
	addsd	.LC_BETA_EPS(%rip), %xmm0
	movsd	R_TAU(%rbp), %xmm1
	divsd	%xmm0, %xmm1
	addsd	.LC_ONE(%rip), %xmm1
	movsd	%xmm1, R_T1(%rbp)

	movsd	R_BETA2(%rbp), %xmm0
	addsd	.LC_BETA_EPS(%rip), %xmm0
	movsd	R_TAU(%rbp), %xmm1
	divsd	%xmm0, %xmm1
	addsd	.LC_ONE(%rip), %xmm1
	movsd	%xmm1, R_T2(%rbp)

	movsd	R_BETA3(%rbp), %xmm0
	addsd	.LC_BETA_EPS(%rip), %xmm0
	movsd	R_TAU(%rbp), %xmm1
	divsd	%xmm0, %xmm1
	addsd	.LC_ONE(%rip), %xmm1
	movsd	%xmm1, R_T3(%rbp)

	/* Unnormalised WENO weights and their sums. */
	movsd	R_T1(%rbp), %xmm0
	mulsd	.LC_01(%rip), %xmm0
	movsd	%xmm0, R_WP1(%rbp)
	movsd	R_T2(%rbp), %xmm1
	mulsd	.LC_06(%rip), %xmm1
	movsd	%xmm1, R_W2(%rbp)
	movsd	R_T3(%rbp), %xmm2
	mulsd	.LC_03(%rip), %xmm2
	movsd	%xmm2, R_WP3(%rbp)
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	movsd	%xmm0, R_DENP(%rbp)

	movsd	R_T1(%rbp), %xmm0
	mulsd	.LC_03(%rip), %xmm0
	movsd	%xmm0, R_WM1(%rbp)
	movsd	R_T3(%rbp), %xmm2
	mulsd	.LC_01(%rip), %xmm2
	movsd	%xmm2, R_WM3(%rbp)
	addsd	R_W2(%rbp), %xmm0
	addsd	%xmm2, %xmm0
	movsd	%xmm0, R_DENM(%rbp)

	/* P1 and its contribution to the plus polynomial sum. */
	movsd	R_QM2(%rbp), %xmm0
	mulsd	.LC_THIRD(%rip), %xmm0
	movsd	R_QM1(%rbp), %xmm1
	mulsd	.LC_SEVEN_SIXTH(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movsd	R_Q0(%rbp), %xmm1
	mulsd	.LC_ELEVEN_SIXTH(%rip), %xmm1
	addsd	%xmm1, %xmm0
	mulsd	R_WP1(%rbp), %xmm0
	movsd	%xmm0, R_NP(%rbp)

	/* M1. */
	movsd	R_QM2(%rbp), %xmm0
	mulsd	.LC_SIXTH(%rip), %xmm0
	movsd	R_QM1(%rbp), %xmm1
	mulsd	.LC_FIVE_SIXTH(%rip), %xmm1
	movsd	R_Q0(%rbp), %xmm2
	mulsd	.LC_THIRD(%rip), %xmm2
	addsd	%xmm2, %xmm1
	subsd	%xmm0, %xmm1
	mulsd	R_WM1(%rbp), %xmm1
	movsd	%xmm1, R_NM(%rbp)

	/* P2. */
	movsd	R_QM1(%rbp), %xmm0
	mulsd	.LC_SIXTH(%rip), %xmm0
	movsd	R_Q0(%rbp), %xmm1
	mulsd	.LC_FIVE_SIXTH(%rip), %xmm1
	movsd	R_Q1(%rbp), %xmm2
	mulsd	.LC_THIRD(%rip), %xmm2
	addsd	%xmm2, %xmm1
	subsd	%xmm0, %xmm1
	mulsd	R_W2(%rbp), %xmm1
	addsd	%xmm1, R_NP(%rbp)

	/* M2. */
	movsd	R_QM1(%rbp), %xmm0
	mulsd	.LC_THIRD(%rip), %xmm0
	movsd	R_Q0(%rbp), %xmm1
	mulsd	.LC_FIVE_SIXTH(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	R_Q1(%rbp), %xmm1
	mulsd	.LC_SIXTH(%rip), %xmm1
	subsd	%xmm1, %xmm0
	mulsd	R_W2(%rbp), %xmm0
	addsd	%xmm0, R_NM(%rbp)

	/* P3. */
	movsd	R_Q0(%rbp), %xmm0
	mulsd	.LC_THIRD(%rip), %xmm0
	movsd	R_Q1(%rbp), %xmm1
	mulsd	.LC_FIVE_SIXTH(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	R_Q2(%rbp), %xmm1
	mulsd	.LC_SIXTH(%rip), %xmm1
	subsd	%xmm1, %xmm0
	mulsd	R_WP3(%rbp), %xmm0
	addsd	%xmm0, R_NP(%rbp)

	/* M3. */
	movsd	R_Q0(%rbp), %xmm0
	mulsd	.LC_ELEVEN_SIXTH(%rip), %xmm0
	movsd	R_Q1(%rbp), %xmm1
	mulsd	.LC_SEVEN_SIXTH(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movsd	R_Q2(%rbp), %xmm1
	mulsd	.LC_THIRD(%rip), %xmm1
	addsd	%xmm1, %xmm0
	mulsd	R_WM3(%rbp), %xmm0
	addsd	%xmm0, R_NM(%rbp)

	/* Flattened plus and minus reconstructions. */
	movsd	L_FLAT(%rbp), %xmm0
	movsd	.LC_ONE(%rip), %xmm1
	subsd	%xmm0, %xmm1

	movsd	R_NP(%rbp), %xmm2
	divsd	R_DENP(%rbp), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	R_Q0(%rbp), %xmm3
	mulsd	%xmm1, %xmm3
	addsd	%xmm3, %xmm2
	movsd	%xmm2, R_RECP(%rbp)

	movsd	R_NM(%rbp), %xmm2
	divsd	R_DENM(%rbp), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	R_Q0(%rbp), %xmm3
	mulsd	%xmm1, %xmm3
	addsd	%xmm3, %xmm2
	movsd	%xmm2, R_RECM(%rbp)

	/* (q+ - q0)(q0 - q-) <= 0 limiter. */
	movsd	R_RECP(%rbp), %xmm0
	subsd	R_Q0(%rbp), %xmm0
	movsd	R_Q0(%rbp), %xmm1
	subsd	R_RECM(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	xorpd	%xmm2, %xmm2
	ucomisd	%xmm2, %xmm0
	jbe	.Lrecon_limited

	cmpq	$0, L_SIDE(%rbp)
	jne	.Lrecon_store_minus
	movsd	R_RECP(%rbp), %xmm0
	jmp	.Lrecon_store
.Lrecon_store_minus:
	movsd	R_RECM(%rbp), %xmm0
.Lrecon_store:
	movsd	%xmm0, (%r11,%rax)
	jmp	.Lrecon_next
.Lrecon_limited:
	movsd	R_Q0(%rbp), %xmm0
	movsd	%xmm0, (%r11,%rax)

.Lrecon_next:
	addq	$8, %rax
	cmpq	$56, %rax
	jb	.Lrecon_var_loop

	cmpq	$0, L_SIDE(%rbp)
	jne	.Lstates_ready
	movq	$1, L_SIDE(%rbp)
	jmp	.Lside_begin

.Lstates_ready:
	/* Density and pressure floors on both reconstructed face states. */
	movsd	L_SMALLDENS(%rbp), %xmm0
	maxsd	QL_RHO(%rbp), %xmm0
	movsd	%xmm0, QL_RHO(%rbp)
	movsd	L_SMALLPRES(%rbp), %xmm0
	maxsd	QL_P(%rbp), %xmm0
	movsd	%xmm0, QL_P(%rbp)
	movsd	L_SMALLDENS(%rbp), %xmm0
	maxsd	QR_RHO(%rbp), %xmm0
	movsd	%xmm0, QR_RHO(%rbp)
	movsd	L_SMALLPRES(%rbp), %xmm0
	maxsd	QR_P(%rbp), %xmm0
	movsd	%xmm0, QR_P(%rbp)

	/* Low-density/low-pressure zero-Riemann-flux test. */
	xorpd	%xmm7, %xmm7

	movsd	QL_RHO(%rbp), %xmm0
	ucomisd	%xmm7, %xmm0
	jbe	.Lcheck_left_p
	ucomisd	L_TINY(%rbp), %xmm0
	jb	.Lriemann_zero
.Lcheck_left_p:
	movsd	QL_P(%rbp), %xmm0
	ucomisd	%xmm7, %xmm0
	jbe	.Lcheck_right_rho
	ucomisd	L_TINY(%rbp), %xmm0
	jb	.Lriemann_zero

.Lcheck_right_rho:
	movsd	QR_RHO(%rbp), %xmm0
	ucomisd	%xmm7, %xmm0
	jbe	.Lcheck_right_p
	ucomisd	L_TINY(%rbp), %xmm0
	jb	.Lriemann_zero
.Lcheck_right_p:
	movsd	QR_P(%rbp), %xmm0
	ucomisd	%xmm7, %xmm0
	jbe	.Lriemann_build
	ucomisd	L_TINY(%rbp), %xmm0
	jb	.Lriemann_zero
	jmp	.Lriemann_build

.Lriemann_zero:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, RF_BASE(%rbp)
	movsd	%xmm0, RF_BASE+8(%rbp)
	movsd	%xmm0, RF_BASE+16(%rbp)
	movsd	%xmm0, RF_BASE+24(%rbp)
	movsd	%xmm0, RF_BASE+32(%rbp)
	jmp	.Lviscosity

.Lriemann_build:
	/* Full conserved state and physical flux on the left. */
	movsd	QL_RHO(%rbp), %xmm0
	movsd	%xmm0, UL_BASE(%rbp)
	movsd	QL_U(%rbp), %xmm1
	movsd	%xmm0, %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, UL_BASE+8(%rbp)
	movsd	%xmm2, FL_BASE(%rbp)
	movsd	%xmm0, %xmm2
	mulsd	QL_V(%rbp), %xmm2
	movsd	%xmm2, UL_BASE+16(%rbp)
	movsd	%xmm0, %xmm2
	mulsd	QL_W(%rbp), %xmm2
	movsd	%xmm2, UL_BASE+24(%rbp)

	movsd	%xmm1, %xmm2
	mulsd	%xmm1, %xmm2
	movsd	QL_V(%rbp), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	movsd	QL_W(%rbp), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	mulsd	%xmm2, %xmm0
	mulsd	.LC_HALF(%rip), %xmm0
	addsd	QL_EPS(%rbp), %xmm0
	movsd	%xmm0, UL_BASE+32(%rbp)

	movsd	UL_BASE+8(%rbp), %xmm1
	movsd	%xmm1, %xmm2
	mulsd	QL_U(%rbp), %xmm2
	addsd	QL_P(%rbp), %xmm2
	movsd	%xmm2, FL_BASE+8(%rbp)
	movsd	%xmm1, %xmm2
	mulsd	QL_V(%rbp), %xmm2
	movsd	%xmm2, FL_BASE+16(%rbp)
	movsd	%xmm1, %xmm2
	mulsd	QL_W(%rbp), %xmm2
	movsd	%xmm2, FL_BASE+24(%rbp)
	addsd	QL_P(%rbp), %xmm0
	mulsd	QL_U(%rbp), %xmm0
	movsd	%xmm0, FL_BASE+32(%rbp)

	/* Full conserved state and physical flux on the right. */
	movsd	QR_RHO(%rbp), %xmm0
	movsd	%xmm0, UR_BASE(%rbp)
	movsd	QR_U(%rbp), %xmm1
	movsd	%xmm0, %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, UR_BASE+8(%rbp)
	movsd	%xmm2, FR_BASE(%rbp)
	movsd	%xmm0, %xmm2
	mulsd	QR_V(%rbp), %xmm2
	movsd	%xmm2, UR_BASE+16(%rbp)
	movsd	%xmm0, %xmm2
	mulsd	QR_W(%rbp), %xmm2
	movsd	%xmm2, UR_BASE+24(%rbp)

	movsd	%xmm1, %xmm2
	mulsd	%xmm1, %xmm2
	movsd	QR_V(%rbp), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	movsd	QR_W(%rbp), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	mul
