	.equ	N_LOC,        -48
	.equ	Q_LOC,        -56
	.equ	SHOCK_LOC,    -64
	.equ	HYBRID_LOC,   -72
	.equ	FLUX_LOC,     -80
	.equ	TINY_LOC,     -88
	.equ	SMALLD_LOC,   -96
	.equ	SMALLP_LOC,  -104
	.equ	CVISC_LOC,   -112
	.equ	STATES_LOC,  -120
	.equ	COEF_LOC,    -128

	.equ	S0,          -144
	.equ	S1,          -152
	.equ	S2,          -160
	.equ	S3,          -168
	.equ	S4,          -176
	.equ	B1,          -184
	.equ	B2,          -192
	.equ	B3,          -200
	.equ	C1,          -208
	.equ	C2,          -216
	.equ	C3,          -224
	.equ	VR,          -232
	.equ	VL,          -240
	.equ	TMP,         -248
	.equ	TAU,         -256

	.equ	SL_LOC,      -264
	.equ	SR_LOC,      -272
	.equ	QS_LOC,      -280
	.equ	PS_LOC,      -288
	.equ	SS_LOC,      -296
	.equ	RFACT_LOC,   -304
	.equ	SDEN_LOC,    -312

	.equ	RES,         -352
	.equ	STAR,        -392
	.equ	NU_LOC,      -400

	/*
	 * Side-data layout, relative to LD_DATA/RD_DATA:
	 *   0..48: rho, u, v, w, p, gamma, internal energy
	 *   56:    sound speed
	 *   64:    total energy per unit volume
	 *   72:    conserved vector, five doubles
	 *   112:   physical flux, five doubles
	 */
	.equ	LD_DATA,     -576
	.equ	RD_DATA,     -736

	.section	.rodata
	.p2align	4
ABS_MASK:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
C_ZERO:
	.double	0.0
C_ONE:
	.double	1.0
C_HALF:
	.double	0.5
C_QUARTER:
	.double	0.25
C_13_12:
	.double	1.083333333333333333333333333333
C_0P85:
	.double	0.85
C_0P75:
	.double	0.75
C_0P1:
	.double	0.1
C_0P3:
	.double	0.3
C_0P6:
	.double	0.6
C_THREE:
	.double	3.0
C_FOUR:
	.double	4.0
C_FIVE:
	.double	5.0
C_SIX:
	.double	6.0
C_SEVEN:
	.double	7.0
C_ELEVEN:
	.double	11.0
C_1EM99:
	.double	1e-99
C_1EM36:
	.double	1e-36

	/*
	 * Construct sound speed, conserved variables, and physical fluxes
	 * for one reconstructed state.
	 */
	.macro	CALC_SIDE sreg, base
	movsd	0(\sreg), %xmm0
	movsd	%xmm0, \base+0(%rbp)
	movsd	8(\sreg), %xmm1
	movsd	%xmm1, \base+8(%rbp)
	movsd	16(\sreg), %xmm1
	movsd	%xmm1, \base+16(%rbp)
	movsd	24(\sreg), %xmm1
	movsd	%xmm1, \base+24(%rbp)
	movsd	32(\sreg), %xmm1
	movsd	%xmm1, \base+32(%rbp)
	movsd	40(\sreg), %xmm1
	movsd	%xmm1, \base+40(%rbp)
	movsd	48(\sreg), %xmm1
	movsd	%xmm1, \base+48(%rbp)

	/* sound speed = sqrt(gamma*p/rho) */
	movsd	40(\sreg), %xmm1
	mulsd	32(\sreg), %xmm1
	divsd	%xmm0, %xmm1
	sqrtsd	%xmm1, %xmm1
	movsd	%xmm1, \base+56(%rbp)

	/* E = rho*(u^2+v^2+w^2)/2 + internal energy */
	movsd	8(\sreg), %xmm2
	mulsd	%xmm2, %xmm2
	movsd	16(\sreg), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	movsd	24(\sreg), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	mulsd	C_HALF(%rip), %xmm2
	mulsd	%xmm0, %xmm2
	addsd	48(\sreg), %xmm2
	movsd	%xmm2, \base+64(%rbp)

	/* Conserved vector. */
	movsd	%xmm0, \base+72(%rbp)
	movsd	8(\sreg), %xmm4
	mulsd	%xmm0, %xmm4
	movsd	%xmm4, \base+80(%rbp)
	movsd	16(\sreg), %xmm5
	mulsd	%xmm0, %xmm5
	movsd	%xmm5, \base+88(%rbp)
	movsd	24(\sreg), %xmm5
	mulsd	%xmm0, %xmm5
	movsd	%xmm5, \base+96(%rbp)
	movsd	%xmm2, \base+104(%rbp)

	/* Physical flux. */
	movsd	%xmm4, \base+112(%rbp)
	movsd	%xmm4, %xmm5
	mulsd	8(\sreg), %xmm5
	addsd	32(\sreg), %xmm5
	movsd	%xmm5, \base+120(%rbp)
	movsd	%xmm4, %xmm5
	mulsd	16(\sreg), %xmm5
	movsd	%xmm5, \base+128(%rbp)
	movsd	%xmm4, %xmm5
	mulsd	24(\sreg), %xmm5
	movsd	%xmm5, \base+136(%rbp)
	movsd	%xmm2, %xmm5
	addsd	32(\sreg), %xmm5
	mulsd	8(\sreg), %xmm5
	movsd	%xmm5, \base+144(%rbp)
	.endm

	.text
	.p2align	4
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
	subq	$768, %rsp

	movq	%rdi, N_LOC(%rbp)
	movq	%rsi, Q_LOC(%rbp)
	movq	%rdx, SHOCK_LOC(%rbp)
	movq	%rcx, HYBRID_LOC(%rbp)
	movq	%r8, FLUX_LOC(%rbp)
	movsd	%xmm0, TINY_LOC(%rbp)
	movsd	%xmm1, SMALLD_LOC(%rbp)
	movsd	%xmm2, SMALLP_LOC(%rbp)
	movsd	%xmm3, CVISC_LOC(%rbp)

	/*
	 * Allocate (n+2) records of fourteen doubles.  For cell c, with
	 * ci=c+1, right-face variables are at record+0 and left-face
	 * variables at record+56.
	 */
	movq	N_LOC(%rbp), %rax
	addq	$2, %rax
	imulq	$112, %rax, %rax
	addq	$15, %rax
	andq	$-16, %rax
	subq	%rax, %rsp
	movq	%rsp, STATES_LOC(%rbp)

	/* Flattening and reconstruction, cell by cell. */
	xorl	%r12d, %r12d
	movq	Q_LOC(%rbp), %r10
	addq	$168, %r10                 /* q base of cell -1 */
	movq	STATES_LOC(%rbp), %r15

.Lrecon_cell:
	movsd	C_ONE(%rip), %xmm0
	movsd	%xmm0, COEF_LOC(%rbp)

	/* j = c-1, c, c+1 */
	leaq	-56(%r10), %r13
	movl	$3, %r14d

.Lflatten_j:
	/* d = |p(j+1)-p(j-1)| */
	movsd	88(%r13), %xmm0
	subsd	-24(%r13), %xmm0
	andpd	ABS_MASK(%rip), %xmm0
	movsd	%xmm0, %xmm2

	/* beta = d/max(|p(j+2)-p(j-2)|,1e-99) */
	movsd	144(%r13), %xmm1
	subsd	-80(%r13), %xmm1
	andpd	ABS_MASK(%rip), %xmm1
	maxsd	C_1EM99(%rip), %xmm1
	movsd	%xmm2, %xmm3
	divsd	%xmm1, %xmm3

	/* z = d/(gamma*p) */
	movsd	40(%r13), %xmm1
	mulsd	32(%r13), %xmm1
	movsd	%xmm2, %xmm4
	divsd	%xmm1, %xmm4

	/* Compression test: u(j+1) < u(j-1). */
	movsd	64(%r13), %xmm0
	comisd	-48(%r13), %xmm0
	jae	.Lflat_no_compression

	/* First candidate, clamped to [0,1]. */
	movsd	C_0P85(%rip), %xmm0
	subsd	%xmm3, %xmm0
	divsd	C_0P1(%rip), %xmm0
	maxsd	C_ZERO(%rip), %xmm0
	minsd	C_ONE(%rip), %xmm0

	/* Second candidate, capped above at one. */
	movsd	C_0P75(%rip), %xmm1
	subsd	%xmm4, %xmm1
	divsd	C_HALF(%rip), %xmm1
	minsd	C_ONE(%rip), %xmm1
	maxsd	%xmm1, %xmm0
	jmp	.Lflat_update_min

.Lflat_no_compression:
	movsd	C_ONE(%rip), %xmm0

.Lflat_update_min:
	movsd	COEF_LOC(%rbp), %xmm1
	minsd	%xmm0, %xmm1
	movsd	%xmm1, COEF_LOC(%rbp)
	addq	$56, %r13
	decl	%r14d
	jnz	.Lflatten_j

	/* Reconstruct each of the seven variables independently. */
	movq	%r10, %rbx
	xorl	%r8d, %r8d                /* byte offset of current variable */
	movl	$7, %r14d

.Lrecon_variable:
	movsd	-112(%rbx), %xmm0
	movsd	%xmm0, S0(%rbp)
	movsd	-56(%rbx), %xmm0
	movsd	%xmm0, S1(%rbp)
	movsd	0(%rbx), %xmm0
	movsd	%xmm0, S2(%rbp)
	movsd	56(%rbx), %xmm0
	movsd	%xmm0, S3(%rbp)
	movsd	112(%rbx), %xmm0
	movsd	%xmm0, S4(%rbp)

	/* b1 */
	movsd	S0(%rbp), %xmm0
	movsd	S1(%rbp), %xmm1
	addsd	%xmm1, %xmm1
	subsd	%xmm1, %xmm0
	addsd	S2(%rbp), %xmm0
	mulsd	%xmm0, %xmm0
	mulsd	C_13_12(%rip), %xmm0

	movsd	S0(%rbp), %xmm2
	movsd	S1(%rbp), %xmm3
	mulsd	C_FOUR(%rip), %xmm3
	subsd	%xmm3, %xmm2
	movsd	S2(%rbp), %xmm3
	mulsd	C_THREE(%rip), %xmm3
	addsd	%xmm3, %xmm2
	mulsd	%xmm2, %xmm2
	mulsd	C_QUARTER(%rip), %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, B1(%rbp)

	/* b2 */
	movsd	S1(%rbp), %xmm0
	movsd	S2(%rbp), %xmm1
	addsd	%xmm1, %xmm1
	subsd	%xmm1, %xmm0
	addsd	S3(%rbp), %xmm0
	mulsd	%xmm0, %xmm0
	mulsd	C_13_12(%rip), %xmm0

	movsd	S1(%rbp), %xmm2
	subsd	S3(%rbp), %xmm2
	mulsd	%xmm2, %xmm2
	mulsd	C_QUARTER(%rip), %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, B2(%rbp)

	/* b3 */
	movsd	S2(%rbp), %xmm0
	movsd	S3(%rbp), %xmm1
	addsd	%xmm1, %xmm1
	subsd	%xmm1, %xmm0
	addsd	S4(%rbp), %xmm0
	mulsd	%xmm0, %xmm0
	mulsd	C_13_12(%rip), %xmm0

	movsd	S2(%rbp), %xmm2
	mulsd	C_THREE(%rip), %xmm2
	movsd	S3(%rbp), %xmm3
	mulsd	C_FOUR(%rip), %xmm3
	subsd	%xmm3, %xmm2
	addsd	S4(%rbp), %xmm2
	mulsd	%xmm2, %xmm2
	mulsd	C_QUARTER(%rip), %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, B3(%rbp)

	/* tau and c1,c2,c3 */
	movsd	B1(%rbp), %xmm0
	subsd	B3(%rbp), %xmm0
	andpd	ABS_MASK(%rip), %xmm0
	movsd	%xmm0, TAU(%rbp)

	movsd	B1(%rbp), %xmm1
	addsd	C_1EM36(%rip), %xmm1
	movsd	TAU(%rbp), %xmm0
	divsd	%xmm1, %xmm0
	addsd	C_ONE(%rip), %xmm0
	movsd	%xmm0, C1(%rbp)

	movsd	B2(%rbp), %xmm1
	addsd	C_1EM36(%rip), %xmm1
	movsd	TAU(%rbp), %xmm0
	divsd	%xmm1, %xmm0
	addsd	C_ONE(%rip), %xmm0
	movsd	%xmm0, C2(%rbp)

	movsd	B3(%rbp), %xmm1
	addsd	C_1EM36(%rip), %xmm1
	movsd	TAU(%rbp), %xmm0
	divsd	%xmm1, %xmm0
	addsd	C_ONE(%rip), %xmm0
	movsd	%xmm0, C3(%rbp)

	/* Right-face weight normalizer: .1*c1+.6*c2+.3*c3. */
	movsd	C1(%rbp), %xmm0
	mulsd	C_0P1(%rip), %xmm0
	movsd	C2(%rbp), %xmm1
	mulsd	C_0P6(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	C3(%rbp), %xmm1
	mulsd	C_0P3(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, TMP(%rbp)

	/* Right polynomials, initially without their common factor 1/6. */
	movsd	S0(%rbp), %xmm0
	addsd	%xmm0, %xmm0
	movsd	S1(%rbp), %xmm1
	mulsd	C_SEVEN(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movsd	S2(%rbp), %xmm1
	mulsd	C_ELEVEN(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, B1(%rbp)

	movsd	S2(%rbp), %xmm0
	mulsd	C_FIVE(%rip), %xmm0
	movsd	S3(%rbp), %xmm1
	addsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	subsd	S1(%rbp), %xmm0
	movsd	%xmm0, B2(%rbp)

	movsd	S2(%rbp), %xmm0
	addsd	%xmm0, %xmm0
	movsd	S3(%rbp), %xmm1
	mulsd	C_FIVE(%rip), %xmm1
	addsd	%xmm1, %xmm0
	subsd	S4(%rbp), %xmm0
	movsd	%xmm0, B3(%rbp)

	/* Weighted right-face value. */
	movsd	B1(%rbp), %xmm0
	movsd	C1(%rbp), %xmm1
	mulsd	C_0P1(%rip), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	B2(%rbp), %xmm2
	movsd	C2(%rbp), %xmm3
	mulsd	C_0P6(%rip), %xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm0
	movsd	B3(%rbp), %xmm2
	movsd	C3(%rbp), %xmm3
	mulsd	C_0P3(%rip), %xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm0
	divsd	C_SIX(%rip), %xmm0
	divsd	TMP(%rbp), %xmm0
	movsd	%xmm0, VR(%rbp)

	/* Left-face weight normalizer: .3*c1+.6*c2+.1*c3. */
	movsd	C1(%rbp), %xmm0
	mulsd	C_0P3(%rip), %xmm0
	movsd	C2(%rbp), %xmm1
	mulsd	C_0P6(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	C3(%rbp), %xmm1
	mulsd	C_0P1(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, TMP(%rbp)

	/* Left polynomials, again without their common factor 1/6. */
	movsd	S1(%rbp), %xmm0
	mulsd	C_FIVE(%rip), %xmm0
	movsd	S2(%rbp), %xmm1
	addsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	subsd	S0(%rbp), %xmm0
	movsd	%xmm0, B1(%rbp)

	movsd	S1(%rbp), %xmm0
	addsd	%xmm0, %xmm0
	movsd	S2(%rbp), %xmm1
	mulsd	C_FIVE(%rip), %xmm1
	addsd	%xmm1, %xmm0
	subsd	S3(%rbp), %xmm0
	movsd	%xmm0, B2(%rbp)

	movsd	S2(%rbp), %xmm0
	mulsd	C_ELEVEN(%rip), %xmm0
	movsd	S3(%rbp), %xmm1
	mulsd	C_SEVEN(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movsd	S4(%rbp), %xmm1
	addsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, B3(%rbp)

	/* Weighted left-face value. */
	movsd	B1(%rbp), %xmm0
	movsd	C1(%rbp), %xmm1
	mulsd	C_0P3(%rip), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	B2(%rbp), %xmm2
	movsd	C2(%rbp), %xmm3
	mulsd	C_0P6(%rip), %xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm0
	movsd	B3(%rbp), %xmm2
	movsd	C3(%rbp), %xmm3
	mulsd	C_0P1(%rip), %xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm0
	divsd	C_SIX(%rip), %xmm0
	divsd	TMP(%rbp), %xmm0
	movsd	%xmm0, VL(%rbp)

	/* Mix both reconstructions with the cell value. */
	movsd	COEF_LOC(%rbp), %xmm3
	movsd	C_ONE(%rip), %xmm4
	subsd	%xmm3, %xmm4

	movsd	VR(%rbp), %xmm0
	mulsd	%xmm3, %xmm0
	movsd	S2(%rbp), %xmm1
	mulsd	%xmm4, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, VR(%rbp)

	movsd	VL(%rbp), %xmm0
	mulsd	%xmm3, %xmm0
	movsd	S2(%rbp), %xmm1
	mulsd	%xmm4, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, VL(%rbp)

	/* Monotonicity limiter. */
	movsd	VR(%rbp), %xmm0
	subsd	S2(%rbp), %xmm0
	movsd	S2(%rbp), %xmm1
	subsd	VL(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	xorpd	%xmm2, %xmm2
	comisd	%xmm2, %xmm0
	jbe	.Lreset_face_values

	movsd	VR(%rbp), %xmm0
	movsd	%xmm0, 0(%r15,%r8,1)
	movsd	VL(%rbp), %xmm0
	movsd	%xmm0, 56(%r15,%r8,1)
	jmp	.Lface_values_done

.Lreset_face_values:
	movsd	S2(%rbp), %xmm0
	movsd	%xmm0, 0(%r15,%r8,1)
	movsd	%xmm0, 56(%r15,%r8,1)

.Lface_values_done:
	addq	$8, %r8
	addq	$8, %rbx
	decl	%r14d
	jnz	.Lrecon_variable

	/* Density and pressure floors on both reconstructed states. */
	movsd	0(%r15), %xmm0
	maxsd	SMALLD_LOC(%rbp), %xmm0
	movsd	%xmm0, 0(%r15)
	movsd	56(%r15), %xmm0
	maxsd	SMALLD_LOC(%rbp), %xmm0
	movsd	%xmm0, 56(%r15)
	movsd	32(%r15), %xmm0
	maxsd	SMALLP_LOC(%rbp), %xmm0
	movsd	%xmm0, 32(%r15)
	movsd	88(%r15), %xmm0
	maxsd	SMALLP_LOC(%rbp), %xmm0
	movsd	%xmm0, 88(%r15)

	addq	$112, %r15
	addq	$56, %r10
	incq	%r12
	movq	N_LOC(%rbp), %rax
	addq	$2, %rax
	cmpq	%rax, %r12
	jl	.Lrecon_cell

	/* Face loop. */
	xorl	%r12d, %r12d               /* f */
	movq	STATES_LOC(%rbp), %r13    /* right state of cell f-1 */
	leaq	168(%r13), %r14           /* left state of cell f */
	movq	FLUX_LOC(%rbp), %r15

.Lface_loop:
	/*
	 * The density/pressure floors make all four quantities positive,
	 * so the positive-but-below-tiny test reduces to a comparison
	 * against tiny.
	 */
	movsd	TINY_LOC(%rbp), %xmm1
	movsd	0(%r13), %xmm0
	comisd	%xmm1, %xmm0
	jb	.Lzero_riemann
	movsd	32(%r13), %xmm0
	comisd	%xmm1, %xmm0
	jb	.Lzero_riemann
	movsd	0(%r14), %xmm0
	comisd	%xmm1, %xmm0
	jb	.Lzero_riemann
	movsd	32(%r14), %xmm0
	comisd	%xmm1, %xmm0
	jb	.Lzero_riemann

	CALC_SIDE	%r13, LD_DATA
	CALC_SIDE	%r14, RD_DATA

	/* Davis wave-speed estimates. */
	movsd	LD_DATA+8(%rbp), %xmm0
	subsd	LD_DATA+56(%rbp), %xmm0
	movsd	RD_DATA+8(%rbp), %xmm1
	subsd	RD_DATA+56(%rbp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, SL_LOC(%rbp)

	movsd	LD_DATA+8(%rbp), %xmm0
	addsd	LD_DATA+56(%rbp), %xmm0
	movsd	RD_DATA+8(%rbp), %xmm1
	addsd	RD_DATA+56(%rbp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, SR_LOC(%rbp)

	movq	HYBRID_LOC(%rbp), %rax
	testq	%rax, %rax
	je	.Lhllc_entry
	movq	SHOCK_LOC(%rbp), %rax
	movq	(%rax,%r12,8), %rcx
	orq	8(%rax,%r12,8), %rcx
	jne	.Lhll_entry
	jmp	.Lhllc_entry

.Lhll_entry:
	/* Hybrid HLL: left flux only when SL > 0. */
	movsd	SL_LOC(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	ja	.Lcopy_left_flux

	movsd	SR_LOC(%rbp), %xmm0
	comisd	%xmm1, %xmm0
	jb	.Lcopy_right_flux

	movsd	SR_LOC(%rbp), %xmm5
	movsd	SL_LOC(%rbp), %xmm6
	movsd	%xmm5, %xmm7
	mulsd	%xmm6, %xmm7             /* SR*SL */
	movsd	%xmm5, %xmm4
	subsd	%xmm6, %xmm4             /* SR-SL */
	xorl	%ebx, %ebx

.Lhll_component:
	movsd	%xmm5, %xmm0
	mulsd	LD_DATA+112(%rbp,%rbx,8), %xmm0
	movsd	%xmm6, %xmm1
	mulsd	RD_DATA+112(%rbp,%rbx,8), %xmm1
	subsd	%xmm1, %xmm0
	movsd	RD_DATA+72(%rbp,%rbx,8), %xmm2
	subsd	LD_DATA+72(%rbp,%rbx,8), %xmm2
	mulsd	%xmm7, %xmm2
	addsd	%xmm2, %xmm0
	divsd	%xmm4, %xmm0
	movsd	%xmm0, RES(%rbp,%rbx,8)
	incq	%rbx
	cmpq	$5, %rbx
	jb	.Lhll_component
	jmp	.Lviscosity

.Lhllc_entry:
	/* HLLC: left physical flux when SL >= 0. */
	movsd	SL_LOC(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	jae	.Lcopy_left_flux

	/* Contact speed qs. */
	movsd	RD_DATA+0(%rbp), %xmm0
	mulsd	RD_DATA+8(%rbp), %xmm0
	movsd	SR_LOC(%rbp), %xmm1
	subsd	RD_DATA+8(%rbp), %xmm1
	mulsd	%xmm1, %xmm0

	movsd	LD_DATA+0(%rbp), %xmm2
	mulsd	LD_DATA+8(%rbp), %xmm2
	movsd	SL_LOC(%rbp), %xmm3
	subsd	LD_DATA+8(%rbp), %xmm3
	mulsd	%xmm3, %xmm2
	subsd	%xmm2, %xmm0
	addsd	LD_DATA+32(%rbp), %xmm0
	subsd	RD_DATA+32(%rbp), %xmm0

	movsd	RD_DATA+0(%rbp), %xmm1
	movsd	SR_LOC(%rbp), %xmm2
	subsd	RD_DATA+8(%rbp), %xmm2
	mulsd	%xmm2, %xmm1
	movsd	LD_DATA+0(%rbp), %xmm3
	movsd	SL_LOC(%rbp), %xmm4
	subsd	LD_DATA+8(%rbp), %xmm4
	mulsd	%xmm4, %xmm3
	subsd	%xmm3, %xmm1
	divsd	%xmm1, %xmm0
	movsd	%xmm0, QS_LOC(%rbp)

	/* Star pressure ps, always using its specified left-side formula. */
	movsd	LD_DATA+0(%rbp), %xmm0
	movsd	SL_LOC(%rbp), %xmm1
	subsd	LD_DATA+8(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	QS_LOC(%rbp), %xmm1
	subsd	LD_DATA+8(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	addsd	LD_DATA+32(%rbp), %xmm0
	movsd	%xmm0, PS_LOC(%rbp)

	movsd	QS_LOC(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	jae	.Lhllc_left_star

	movsd	SR_LOC(%rbp), %xmm0
	comisd	%xmm1, %xmm0
	jae	.Lhllc_right_star
	jmp	.Lcopy_right_flux

.Lhllc_left_star:
	leaq	LD_DATA(%rbp), %r11
	movsd	SL_LOC(%rbp), %xmm0
	movsd	%xmm0, SS_LOC(%rbp)
	jmp	.Lhllc_make_star

.Lhllc_right_star:
	leaq	RD_DATA(%rbp), %r11
	movsd	SR_LOC(%rbp), %xmm0
	movsd	%xmm0, SS_LOC(%rbp)

.Lhllc_make_star:
	/* r = (S-u)/(S-qs) */
	movsd	SS_LOC(%rbp), %xmm0
	subsd	8(%r11), %xmm0
	movsd	SS_LOC(%rbp), %xmm1
	subsd	QS_LOC(%rbp), %xmm1
	movsd	%xmm1, SDEN_LOC(%rbp)
	divsd	%xmm1, %xmm0
	movsd	%xmm0, RFACT_LOC(%rbp)

	/* Star conserved state. */
	movsd	0(%r11), %xmm0
	mulsd	RFACT_LOC(%rbp), %xmm0
	movsd	%xmm0, STAR+0(%rbp)
	mulsd	QS_LOC(%rbp), %xmm0
	movsd	%xmm0, STAR+8(%rbp)

	movsd	0(%r11), %xmm0
	mulsd	16(%r11), %xmm0
	mulsd	RFACT_LOC(%rbp), %xmm0
	movsd	%xmm0, STAR+16(%rbp)

	movsd	0(%r11), %xmm0
	mulsd	24(%r11), %xmm0
	mulsd	RFACT_LOC(%rbp), %xmm0
	movsd	%xmm0, STAR+24(%rbp)

	movsd	64(%r11), %xmm0
	mulsd	RFACT_LOC(%rbp), %xmm0
	movsd	PS_LOC(%rbp), %xmm1
	mulsd	QS_LOC(%rbp), %xmm1
	movsd	32(%r11), %xmm2
	mulsd	8(%r11), %xmm2
	subsd	%xmm2, %xmm1
	divsd	SDEN_LOC(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, STAR+32(%rbp)

	/* Fstar = F + S*(Ustar-U). */
	xorl	%ebx, %ebx
.Lhllc_component:
	movsd	STAR(%rbp,%rbx,8), %xmm0
	subsd	72(%r11,%rbx,8), %xmm0
	mulsd	SS_LOC(%rbp), %xmm0
	addsd	112(%r11,%rbx,8), %xmm0
	movsd	%xmm0, RES(%rbp,%rbx,8)
	incq	%rbx
	cmpq	$5, %rbx
	jb	.Lhllc_component
	jmp	.Lviscosity

.Lcopy_left_flux:
	leaq	LD_DATA(%rbp), %r11
	jmp	.Lcopy_physical_flux

.Lcopy_right_flux:
	leaq	RD_DATA(%rbp), %r11

.Lcopy_physical_flux:
	xorl	%ebx, %ebx
.Lcopy_physical_loop:
	movsd	112(%r11,%rbx,8), %xmm0
	movsd	%xmm0, RES(%rbp,%rbx,8)
	incq	%rbx
	cmpq	$5, %rbx
	jb	.Lcopy_physical_loop
	jmp	.Lviscosity

.Lzero_riemann:
	pxor	%xmm0, %xmm0
	movsd	%xmm0, RES+0(%rbp)
	movsd	%xmm0, RES+8(%rbp)
	movsd	%xmm0, RES+16(%rbp)
	movsd	%xmm0, RES+24(%rbp)
	movsd	%xmm0, RES+32(%rbp)

.Lviscosity:
	/* A is original cell f-1, B is original cell f. */
	movq	%r12, %rax
	imulq	$56, %rax, %rax
	movq	Q_LOC(%rbp), %r11
	leaq	168(%r11,%rax), %r11
	leaq	56(%r11), %r9

	movsd	CVISC_LOC(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	je	.Lcopy_result

	/* nu = cvisc*max(uA-uB,0) */
	movsd	8(%r11), %xmm0
	subsd	8(%r9), %xmm0
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0
	mulsd	CVISC_LOC(%rbp), %xmm0
	movsd	%xmm0, NU_LOC(%rbp)

	/* Mass. */
	movsd	0(%r11), %xmm0
	subsd	0(%r9), %xmm0
	mulsd	NU_LOC(%rbp), %xmm0
	addsd	RES+0(%rbp), %xmm0
	movsd	%xmm0, 0(%r15)

	/* X momentum. */
	movsd	0(%r11), %xmm0
	mulsd	8(%r11), %xmm0
	movsd	0(%r9), %xmm1
	mulsd	8(%r9), %xmm1
	subsd	%xmm1, %xmm0
	mulsd	NU_LOC(%rbp), %xmm0
	addsd	RES+8(%rbp), %xmm0
	movsd	%xmm0, 8(%r15)

	/* Y momentum. */
	movsd	0(%r11), %xmm0
	mulsd	16(%r11), %xmm0
	movsd	0(%r9), %xmm1
	mulsd	16(%r9), %xmm1
	subsd	%xmm1, %xmm0
	mulsd	NU_LOC(%rbp), %xmm0
	addsd	RES+16(%rbp), %xmm0
	movsd	%xmm0, 16(%r15)

	/* Z momentum. */
	movsd	0(%r11), %xmm0
	mulsd	24(%r11), %xmm0
	movsd	0(%r9), %xmm1
	mulsd	24(%r9), %xmm1
	subsd	%xmm1, %xmm0
	mulsd	NU_LOC(%rbp), %xmm0
	addsd	RES+24(%rbp), %xmm0
	movsd	%xmm0, 24(%r15)

	/* Conserved total-energy difference between A and B. */
	movsd	8(%r11), %xmm0
	mulsd	%xmm0, %xmm0
	movsd	16(%r11), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	24(%r11), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	mulsd	C_HALF(%rip), %xmm0
	mulsd	0(%r11), %xmm0
	addsd	48(%r11), %xmm0

	movsd	8(%r9), %xmm2
	mulsd	%xmm2, %xmm2
	movsd	16(%r9), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	movsd	24(%r9), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	mulsd	C_HALF(%rip), %xmm2
	mulsd	0(%r9), %xmm2
	addsd	48(%r9), %xmm2

	subsd	%xmm2, %xmm0
	mulsd	NU_LOC(%rbp), %xmm0
	addsd	RES+32(%rbp), %xmm0
	movsd	%xmm0, 32(%r15)
	jmp	.Lface_done

.Lcopy_result:
	movsd	RES+0(%rbp), %xmm0
	movsd	%xmm0, 0(%r15)
	movsd	RES+8(%rbp), %xmm0
	movsd	%xmm0, 8(%r15)
	movsd	RES+16(%rbp), %xmm0
	movsd	%xmm0, 16(%r15)
	movsd	RES+24(%rbp), %xmm0
	movsd	%xmm0, 24(%r15)
	movsd	RES+32(%rbp), %xmm0
	movsd	%xmm0, 32(%r15)

.Lface_done:
	addq	$112, %r13
	addq	$112, %r14
	addq	$40, %r15
	incq	%r12
	movq	N_LOC(%rbp), %rax
	cmpq	%rax, %r12
	jle	.Lface_loop

	leaq	-40(%rbp), %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	spark_faceflux, .-spark_faceflux

	.section	.note.GNU-stack,"",@progbits
