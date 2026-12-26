	.text

	.equ F_TINY,       0
	.equ F_SMALLDENS,  8
	.equ F_SMALLPRES, 16
	.equ F_CVISC,     24
	.equ F_HYBRID,    32
	.equ F_CHI,       40

	.equ F_PREV,      56
	.equ F_LEFT,     112
	.equ F_RIGHT,    168

	.equ F_CL,       224
	.equ F_CR,       272
	.equ F_FL,       320
	.equ F_FR,       368

	.equ F_SL,       416
	.equ F_SR,       424
	.equ F_QS,       432
	.equ F_PS,       440
	.equ F_SNDL,     448
	.equ F_SNDR,     456

	.equ F_STAR,     464
	.equ F_B1,       504
	.equ F_B2,       512
	.equ F_B3,       520
	.equ F_TAU,      528
	.equ F_C1,       536
	.equ F_C2,       544
	.equ F_C3,       552
	.equ F_DR,       560
	.equ F_DL,       568
	.equ F_RVAL,     576
	.equ F_LVAL,     584
	.equ F_R1,       592
	.equ F_R2,       600
	.equ F_R3,       608
	.equ F_L1,       616
	.equ F_L2,       624
	.equ F_L3,       632
	.equ F_S2,       640

	.equ F_S,        648
	.equ F_SIDE,     656
	.equ F_CONS,     664
	.equ F_PHYS,     672
	.equ F_OUT,      680
	.equ F_NU,       688
	.equ F_DENOM,    696
	.equ F_R,        704

	.equ FRAME_SIZE, 768

/* Construct conserved variables, physical flux, and sound speed for one side. */
	.macro MAKE_SIDE st, co, fl, sn
	leaq	\st(%rsp), %rax
	leaq	\co(%rsp), %rdx
	leaq	\fl(%rsp), %rdi

	movsd	0(%rax), %xmm0
	movsd	%xmm0, 0(%rdx)
	movsd	8(%rax), %xmm1

	movsd	%xmm0, %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, 8(%rdx)
	movsd	%xmm2, 0(%rdi)

	movsd	%xmm2, %xmm3
	mulsd	%xmm1, %xmm3
	addsd	32(%rax), %xmm3
	movsd	%xmm3, 8(%rdi)

	movsd	16(%rax), %xmm3
	movsd	%xmm0, %xmm4
	mulsd	%xmm3, %xmm4
	movsd	%xmm4, 16(%rdx)
	movsd	%xmm4, %xmm5
	mulsd	%xmm1, %xmm5
	movsd	%xmm5, 16(%rdi)

	movsd	24(%rax), %xmm3
	movsd	%xmm0, %xmm4
	mulsd	%xmm3, %xmm4
	movsd	%xmm4, 24(%rdx)
	movsd	%xmm4, %xmm5
	mulsd	%xmm1, %xmm5
	movsd	%xmm5, 24(%rdi)

	movsd	8(%rax), %xmm3
	mulsd	%xmm3, %xmm3
	movsd	16(%rax), %xmm4
	mulsd	%xmm4, %xmm4
	addsd	%xmm4, %xmm3
	movsd	24(%rax), %xmm4
	mulsd	%xmm4, %xmm4
	addsd	%xmm4, %xmm3
	mulsd	0(%rax), %xmm3
	mulsd	.LC_half(%rip), %xmm3
	addsd	48(%rax), %xmm3
	movsd	%xmm3, 32(%rdx)

	addsd	32(%rax), %xmm3
	mulsd	8(%rax), %xmm3
	movsd	%xmm3, 32(%rdi)

	movsd	40(%rax), %xmm3
	mulsd	32(%rax), %xmm3
	divsd	0(%rax), %xmm3
	sqrtsd	%xmm3, %xmm3
	movsd	%xmm3, \sn(%rsp)
	.endm

	.globl spark_faceflux
	.type spark_faceflux, @function
	.p2align 4
spark_faceflux:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$FRAME_SIZE, %rsp

	movq	%rdi, %rbp
	movq	%rsi, %rbx
	movq	%rdx, %r12
	movq	%r8, %r13
	movsd	%xmm0, F_TINY(%rsp)
	movsd	%xmm1, F_SMALLDENS(%rsp)
	movsd	%xmm2, F_SMALLPRES(%rsp)
	movsd	%xmm3, F_CVISC(%rsp)
	movq	%rcx, F_HYBRID(%rsp)

	leaq	168(%rbx), %r14
	movq	$-1, %r15

.Lcell_loop:
	/* Flattening coefficient for the current cell. */
	movsd	.LC_one(%rip), %xmm10
	leaq	-56(%r14), %r8
	movl	$3, %ecx

.Lflatten_j:
	movsd	64(%r8), %xmm0
	movsd	-48(%r8), %xmm1
	comisd	%xmm1, %xmm0
	jae	.Lflatten_value_one

	movsd	88(%r8), %xmm2
	subsd	-24(%r8), %xmm2
	andpd	.LC_abs_mask(%rip), %xmm2

	movsd	144(%r8), %xmm3
	subsd	-80(%r8), %xmm3
	andpd	.LC_abs_mask(%rip), %xmm3
	movsd	.LC_beta_floor(%rip), %xmm4
	maxsd	%xmm4, %xmm3

	movsd	%xmm2, %xmm5
	divsd	%xmm3, %xmm2

	movsd	40(%r8), %xmm3
	mulsd	32(%r8), %xmm3
	divsd	%xmm3, %xmm5

	movsd	.LC_085(%rip), %xmm0
	subsd	%xmm2, %xmm0
	movsd	.LC_085(%rip), %xmm6
	subsd	.LC_075(%rip), %xmm6
	divsd	%xmm6, %xmm0
	pxor	%xmm6, %xmm6
	maxsd	%xmm6, %xmm0
	movsd	.LC_one(%rip), %xmm1
	minsd	%xmm1, %xmm0

	movsd	.LC_075(%rip), %xmm2
	subsd	%xmm5, %xmm2
	divsd	.LC_half(%rip), %xmm2
	minsd	%xmm1, %xmm2
	maxsd	%xmm2, %xmm0
	jmp	.Lflatten_have_value

.Lflatten_value_one:
	movsd	.LC_one(%rip), %xmm0

.Lflatten_have_value:
	minsd	%xmm0, %xmm10
	addq	$56, %r8
	decl	%ecx
	jnz	.Lflatten_j

	movsd	%xmm10, F_CHI(%rsp)

	/* Reconstruct all seven variables independently. */
	xorl	%edi, %edi

.Lreconstruct_variable:
	leaq	(%r14,%rdi,8), %r8
	movsd	0(%r8), %xmm0
	movsd	%xmm0, F_S2(%rsp)

	/* b1 */
	movsd	-112(%r8), %xmm0
	movsd	-56(%r8), %xmm1
	addsd	%xmm1, %xmm1
	subsd	%xmm1, %xmm0
	addsd	0(%r8), %xmm0
	mulsd	%xmm0, %xmm0
	mulsd	.LC_13_12(%rip), %xmm0

	movsd	-112(%r8), %xmm1
	movsd	-56(%r8), %xmm2
	mulsd	.LC_four(%rip), %xmm2
	subsd	%xmm2, %xmm1
	movsd	0(%r8), %xmm2
	mulsd	.LC_three(%rip), %xmm2
	addsd	%xmm2, %xmm1
	mulsd	%xmm1, %xmm1
	mulsd	.LC_quarter(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, F_B1(%rsp)

	/* b2 */
	movsd	-56(%r8), %xmm0
	movsd	0(%r8), %xmm1
	addsd	%xmm1, %xmm1
	subsd	%xmm1, %xmm0
	addsd	56(%r8), %xmm0
	mulsd	%xmm0, %xmm0
	mulsd	.LC_13_12(%rip), %xmm0

	movsd	-56(%r8), %xmm1
	subsd	56(%r8), %xmm1
	mulsd	%xmm1, %xmm1
	mulsd	.LC_quarter(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, F_B2(%rsp)

	/* b3 */
	movsd	0(%r8), %xmm0
	movsd	56(%r8), %xmm1
	addsd	%xmm1, %xmm1
	subsd	%xmm1, %xmm0
	addsd	112(%r8), %xmm0
	mulsd	%xmm0, %xmm0
	mulsd	.LC_13_12(%rip), %xmm0

	movsd	0(%r8), %xmm1
	mulsd	.LC_three(%rip), %xmm1
	movsd	56(%r8), %xmm2
	mulsd	.LC_four(%rip), %xmm2
	subsd	%xmm2, %xmm1
	addsd	112(%r8), %xmm1
	mulsd	%xmm1, %xmm1
	mulsd	.LC_quarter(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, F_B3(%rsp)

	movsd	F_B1(%rsp), %xmm0
	subsd	F_B3(%rsp), %xmm0
	andpd	.LC_abs_mask(%rip), %xmm0
	movsd	%xmm0, F_TAU(%rsp)

	movsd	F_B1(%rsp), %xmm1
	addsd	.LC_epsilon(%rip), %xmm1
	divsd	%xmm1, %xmm0
	addsd	.LC_one(%rip), %xmm0
	movsd	%xmm0, F_C1(%rsp)

	movsd	F_TAU(%rsp), %xmm0
	movsd	F_B2(%rsp), %xmm1
	addsd	.LC_epsilon(%rip), %xmm1
	divsd	%xmm1, %xmm0
	addsd	.LC_one(%rip), %xmm0
	movsd	%xmm0, F_C2(%rsp)

	movsd	F_TAU(%rsp), %xmm0
	movsd	F_B3(%rsp), %xmm1
	addsd	.LC_epsilon(%rip), %xmm1
	divsd	%xmm1, %xmm0
	addsd	.LC_one(%rip), %xmm0
	movsd	%xmm0, F_C3(%rsp)

	/* The three right-face polynomials. */
	movsd	-112(%r8), %xmm0
	addsd	%xmm0, %xmm0
	movsd	-56(%r8), %xmm1
	mulsd	.LC_seven(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movsd	0(%r8), %xmm1
	mulsd	.LC_eleven(%rip), %xmm1
	addsd	%xmm1, %xmm0
	divsd	.LC_six(%rip), %xmm0
	movsd	%xmm0, F_R1(%rsp)

	movsd	0(%r8), %xmm0
	mulsd	.LC_five(%rip), %xmm0
	movsd	56(%r8), %xmm1
	addsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	subsd	-56(%r8), %xmm0
	divsd	.LC_six(%rip), %xmm0
	movsd	%xmm0, F_R2(%rsp)

	movsd	0(%r8), %xmm0
	addsd	%xmm0, %xmm0
	movsd	56(%r8), %xmm1
	mulsd	.LC_five(%rip), %xmm1
	addsd	%xmm1, %xmm0
	subsd	112(%r8), %xmm0
	divsd	.LC_six(%rip), %xmm0
	movsd	%xmm0, F_R3(%rsp)

	/* The three left-face polynomials. */
	movsd	-56(%r8), %xmm0
	mulsd	.LC_five(%rip), %xmm0
	movsd	0(%r8), %xmm1
	addsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	subsd	-112(%r8), %xmm0
	divsd	.LC_six(%rip), %xmm0
	movsd	%xmm0, F_L1(%rsp)

	movsd	-56(%r8), %xmm0
	addsd	%xmm0, %xmm0
	movsd	0(%r8), %xmm1
	mulsd	.LC_five(%rip), %xmm1
	addsd	%xmm1, %xmm0
	subsd	56(%r8), %xmm0
	divsd	.LC_six(%rip), %xmm0
	movsd	%xmm0, F_L2(%rsp)

	movsd	0(%r8), %xmm0
	mulsd	.LC_eleven(%rip), %xmm0
	movsd	112(%r8), %xmm1
	addsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	56(%r8), %xmm1
	mulsd	.LC_seven(%rip), %xmm1
	subsd	%xmm1, %xmm0
	divsd	.LC_six(%rip), %xmm0
	movsd	%xmm0, F_L3(%rsp)

	/* Weight normalizers. */
	movsd	F_C1(%rsp), %xmm0
	mulsd	.LC_w1(%rip), %xmm0
	movsd	F_C2(%rsp), %xmm1
	mulsd	.LC_w2(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	F_C3(%rsp), %xmm1
	mulsd	.LC_w3(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, F_DR(%rsp)

	movsd	F_C1(%rsp), %xmm0
	mulsd	.LC_w3(%rip), %xmm0
	movsd	F_C2(%rsp), %xmm1
	mulsd	.LC_w2(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	F_C3(%rsp), %xmm1
	mulsd	.LC_w1(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, F_DL(%rsp)

	/* Weighted right-face value. */
	movsd	F_C1(%rsp), %xmm0
	mulsd	.LC_w1(%rip), %xmm0
	mulsd	F_R1(%rsp), %xmm0
	movsd	F_C2(%rsp), %xmm1
	mulsd	.LC_w2(%rip), %xmm1
	mulsd	F_R2(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	F_C3(%rsp), %xmm1
	mulsd	.LC_w3(%rip), %xmm1
	mulsd	F_R3(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	divsd	F_DR(%rsp), %xmm0
	movsd	%xmm0, F_RVAL(%rsp)

	/* Weighted left-face value. */
	movsd	F_C1(%rsp), %xmm0
	mulsd	.LC_w3(%rip), %xmm0
	mulsd	F_L1(%rsp), %xmm0
	movsd	F_C2(%rsp), %xmm1
	mulsd	.LC_w2(%rip), %xmm1
	mulsd	F_L2(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	F_C3(%rsp), %xmm1
	mulsd	.LC_w1(%rip), %xmm1
	mulsd	F_L3(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	divsd	F_DL(%rsp), %xmm0
	movsd	%xmm0, F_LVAL(%rsp)

	/* Mix with the cell value. */
	movsd	F_CHI(%rsp), %xmm4
	movsd	.LC_one(%rip), %xmm5
	subsd	%xmm4, %xmm5

	movsd	F_RVAL(%rsp), %xmm0
	mulsd	%xmm4, %xmm0
	movsd	F_S2(%rsp), %xmm1
	mulsd	%xmm5, %xmm1
	addsd	%xmm1, %xmm0

	movsd	F_LVAL(%rsp), %xmm2
	mulsd	%xmm4, %xmm2
	movsd	F_S2(%rsp), %xmm1
	mulsd	%xmm5, %xmm1
	addsd	%xmm1, %xmm2

	/* Monotonicity limiter. */
	movsd	%xmm0, %xmm3
	subsd	F_S2(%rsp), %xmm3
	movsd	F_S2(%rsp), %xmm6
	subsd	%xmm2, %xmm6
	mulsd	%xmm6, %xmm3
	pxor	%xmm6, %xmm6
	comisd	%xmm6, %xmm3
	jbe	.Lreconstruct_use_cell
	jmp	.Lreconstruct_after_limiter

.Lreconstruct_use_cell:
	movsd	F_S2(%rsp), %xmm0
	movsd	%xmm0, %xmm2

.Lreconstruct_after_limiter:
	testq	%rdi, %rdi
	jnz	.Lreconstruct_check_pressure
	movsd	F_SMALLDENS(%rsp), %xmm1
	maxsd	%xmm1, %xmm0
	maxsd	%xmm1, %xmm2
	jmp	.Lreconstruct_store

.Lreconstruct_check_pressure:
	cmpq	$4, %rdi
	jne	.Lreconstruct_store
	movsd	F_SMALLPRES(%rsp), %xmm1
	maxsd	%xmm1, %xmm0
	maxsd	%xmm1, %xmm2

.Lreconstruct_store:
	movsd	%xmm2, F_LEFT(%rsp,%rdi,8)
	movsd	%xmm0, F_RIGHT(%rsp,%rdi,8)
	incq	%rdi
	cmpq	$7, %rdi
	jb	.Lreconstruct_variable

	cmpq	$-1, %r15
	je	.Ladvance_cell

	/* Address of flux through face f = current cell index. */
	leaq	(%r15,%r15,4), %rax
	leaq	(%r13,%rax,8), %rax
	movq	%rax, F_OUT(%rsp)

	/* Zero-flux test for exceptionally small positive states. */
	pxor	%xmm7, %xmm7

	movsd	F_PREV(%rsp), %xmm0
	comisd	%xmm7, %xmm0
	jbe	.Ltiny_check_rhor
	movsd	F_TINY(%rsp), %xmm1
	comisd	%xmm1, %xmm0
	jb	.Lzero_face

.Ltiny_check_rhor:
	movsd	F_LEFT(%rsp), %xmm0
	comisd	%xmm7, %xmm0
	jbe	.Ltiny_check_pl
	movsd	F_TINY(%rsp), %xmm1
	comisd	%xmm1, %xmm0
	jb	.Lzero_face

.Ltiny_check_pl:
	movsd	F_PREV+32(%rsp), %xmm0
	comisd	%xmm7, %xmm0
	jbe	.Ltiny_check_pr
	movsd	F_TINY(%rsp), %xmm1
	comisd	%xmm1, %xmm0
	jb	.Lzero_face

.Ltiny_check_pr:
	movsd	F_LEFT+32(%rsp), %xmm0
	comisd	%xmm7, %xmm0
	jbe	.Lriemann_states
	movsd	F_TINY(%rsp), %xmm1
	comisd	%xmm1, %xmm0
	jb	.Lzero_face

.Lriemann_states:
	MAKE_SIDE F_PREV, F_CL, F_FL, F_SNDL
	MAKE_SIDE F_LEFT, F_CR, F_FR, F_SNDR

	movsd	F_PREV+8(%rsp), %xmm0
	subsd	F_SNDL(%rsp), %xmm0
	movsd	F_LEFT+8(%rsp), %xmm1
	subsd	F_SNDR(%rsp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, F_SL(%rsp)

	movsd	F_PREV+8(%rsp), %xmm0
	addsd	F_SNDL(%rsp), %xmm0
	movsd	F_LEFT+8(%rsp), %xmm1
	addsd	F_SNDR(%rsp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, F_SR(%rsp)

	movq	F_HYBRID(%rsp), %rax
	testq	%rax, %rax
	je	.Lhllc_start
	movq	(%r12,%r15,8), %rax
	orq	8(%r12,%r15,8), %rax
	testq	%rax, %rax
	je	.Lhllc_start

	/* Hybrid HLL solver on flagged faces. */
	movsd	F_SL(%rsp), %xmm0
	pxor	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	ja	.Luse_left_flux

	movsd	F_SR(%rsp), %xmm0
	comisd	%xmm1, %xmm0
	jb	.Luse_right_flux

	movsd	F_SR(%rsp), %xmm0
	movsd	F_SL(%rsp), %xmm1
	movsd	%xmm0, %xmm4
	mulsd	%xmm1, %xmm4
	movsd	%xmm0, %xmm5
	subsd	%xmm1, %xmm5
	movq	F_OUT(%rsp), %r11
	xorl	%edx, %edx

.Lhll_component:
	movsd	F_FL(%rsp,%rdx,8), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	F_FR(%rsp,%rdx,8), %xmm3
	mulsd	%xmm1, %xmm3
	subsd	%xmm3, %xmm2
	movsd	F_CR(%rsp,%rdx,8), %xmm3
	subsd	F_CL(%rsp,%rdx,8), %xmm3
	mulsd	%xmm4, %xmm3
	addsd	%xmm3, %xmm2
	divsd	%xmm5, %xmm2
	movsd	%xmm2, (%r11,%rdx,8)
	incq	%rdx
	cmpq	$5, %rdx
	jb	.Lhll_component
	jmp	.Lviscosity

.Lhllc_start:
	movsd	F_SL(%rsp), %xmm0
	pxor	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	jae	.Luse_left_flux

	/* Contact speed. */
	movsd	F_SR(%rsp), %xmm0
	subsd	F_LEFT+8(%rsp), %xmm0
	movsd	F_CR+8(%rsp), %xmm1
	mulsd	%xmm0, %xmm1
	mulsd	F_CR(%rsp), %xmm0

	movsd	F_SL(%rsp), %xmm2
	subsd	F_PREV+8(%rsp), %xmm2
	movsd	F_CL+8(%rsp), %xmm3
	mulsd	%xmm2, %xmm3
	subsd	%xmm3, %xmm1
	addsd	F_PREV+32(%rsp), %xmm1
	subsd	F_LEFT+32(%rsp), %xmm1

	mulsd	F_PREV(%rsp), %xmm2
	subsd	%xmm2, %xmm0
	divsd	%xmm0, %xmm1
	movsd	%xmm1, F_QS(%rsp)

	/* Star-region pressure. */
	movsd	F_SL(%rsp), %xmm0
	subsd	F_PREV+8(%rsp), %xmm0
	mulsd	F_PREV(%rsp), %xmm0
	movsd	F_QS(%rsp), %xmm1
	subsd	F_PREV+8(%rsp), %xmm1
	mulsd	%xmm1, %xmm0
	addsd	F_PREV+32(%rsp), %xmm0
	movsd	%xmm0, F_PS(%rsp)

	pxor	%xmm1, %xmm1
	movsd	F_QS(%rsp), %xmm0
	comisd	%xmm1, %xmm0
	jae	.Lstar_from_left

	movsd	F_SR(%rsp), %xmm0
	comisd	%xmm1, %xmm0
	jae	.Lstar_from_right
	jmp	.Luse_right_flux

.Lstar_from_left:
	leaq	F_PREV(%rsp), %rax
	movq	%rax, F_SIDE(%rsp)
	leaq	F_CL(%rsp), %rax
	movq	%rax, F_CONS(%rsp)
	leaq	F_FL(%rsp), %rax
	movq	%rax, F_PHYS(%rsp)
	movsd	F_SL(%rsp), %xmm0
	movsd	%xmm0, F_S(%rsp)
	jmp	.Lbuild_star

.Lstar_from_right:
	leaq	F_LEFT(%rsp), %rax
	movq	%rax, F_SIDE(%rsp)
	leaq	F_CR(%rsp), %rax
	movq	%rax, F_CONS(%rsp)
	leaq	F_FR(%rsp), %rax
	movq	%rax, F_PHYS(%rsp)
	movsd	F_SR(%rsp), %xmm0
	movsd	%xmm0, F_S(%rsp)

.Lbuild_star:
	movq	F_SIDE(%rsp), %r8
	movsd	F_S(%rsp), %xmm0
	movsd	%xmm0, %xmm1
	subsd	8(%r8), %xmm1
	movsd	%xmm0, %xmm2
	subsd	F_QS(%rsp), %xmm2
	movsd	%xmm2, F_DENOM(%rsp)
	movsd	%xmm1, %xmm3
	divsd	%xmm2, %xmm3
	movsd	%xmm3, F_R(%rsp)

	movsd	0(%r8), %xmm4
	mulsd	%xmm3, %xmm4
	movsd	%xmm4, F_STAR(%rsp)

	movsd	%xmm4, %xmm5
	mulsd	F_QS(%rsp), %xmm5
	movsd	%xmm5, F_STAR+8(%rsp)

	movsd	16(%r8), %xmm5
	mulsd	0(%r8), %xmm5
	mulsd	%xmm3, %xmm5
	movsd	%xmm5, F_STAR+16(%rsp)

	movsd	24(%r8), %xmm5
	mulsd	0(%r8), %xmm5
	mulsd	%xmm3, %xmm5
	movsd	%xmm5, F_STAR+24(%rsp)

	movq	F_CONS(%rsp), %rsi
	movsd	32(%rsi), %xmm5
	mulsd	%xmm3, %xmm5
	movsd	F_PS(%rsp), %xmm6
	mulsd	F_QS(%rsp), %xmm6
	movsd	32(%r8), %xmm7
	mulsd	8(%r8), %xmm7
	subsd	%xmm7, %xmm6
	divsd	F_DENOM(%rsp), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, F_STAR+32(%rsp)

	movq	F_CONS(%rsp), %rsi
	movq	F_PHYS(%rsp), %rdi
	leaq	F_STAR(%rsp), %rdx
	movq	F_OUT(%rsp), %r11
	movsd	F_S(%rsp), %xmm4
	movl	$5, %ecx

.Lstar_flux_component:
	movsd	(%rdx), %xmm0
	subsd	(%rsi), %xmm0
	mulsd	%xmm4, %xmm0
	addsd	(%rdi), %xmm0
	movsd	%xmm0, (%r11)
	addq	$8, %rdx
	addq	$8, %rsi
	addq	$8, %rdi
	addq	$8, %r11
	decl	%ecx
	jnz	.Lstar_flux_component
	jmp	.Lviscosity

.Luse_left_flux:
	leaq	F_FL(%rsp), %rsi
	jmp	.Lcopy_physical_flux

.Luse_right_flux:
	leaq	F_FR(%rsp), %rsi

.Lcopy_physical_flux:
	movq	F_OUT(%rsp), %rdi
	movl	$5, %ecx
.Lcopy_flux_loop:
	movsd	(%rsi), %xmm0
	movsd	%xmm0, (%rdi)
	addq	$8, %rsi
	addq	$8, %rdi
	decl	%ecx
	jnz	.Lcopy_flux_loop
	jmp	.Lviscosity

.Lzero_face:
	movq	F_OUT(%rsp), %rdi
	pxor	%xmm0, %xmm0
	movl	$5, %ecx
.Lzero_flux_loop:
	movsd	%xmm0, (%rdi)
	addq	$8, %rdi
	decl	%ecx
	jnz	.Lzero_flux_loop

.Lviscosity:
	movsd	-48(%r14), %xmm0
	subsd	8(%r14), %xmm0
	pxor	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0
	mulsd	F_CVISC(%rsp), %xmm0
	movsd	%xmm0, F_NU(%rsp)

	leaq	-56(%r14), %r8
	movq	%r14, %r9
	movq	F_OUT(%rsp), %r11

	/* Mass. */
	movsd	0(%r8), %xmm1
	subsd	0(%r9), %xmm1
	mulsd	F_NU(%rsp), %xmm1
	addsd	0(%r11), %xmm1
	movsd	%xmm1, 0(%r11)

	/* X-momentum. */
	movsd	0(%r8), %xmm1
	mulsd	8(%r8), %xmm1
	movsd	0(%r9), %xmm2
	mulsd	8(%r9), %xmm2
	subsd	%xmm2, %xmm1
	mulsd	F_NU(%rsp), %xmm1
	addsd	8(%r11), %xmm1
	movsd	%xmm1, 8(%r11)

	/* Y-momentum. */
	movsd	0(%r8), %xmm1
	mulsd	16(%r8), %xmm1
	movsd	0(%r9), %xmm2
	mulsd	16(%r9), %xmm2
	subsd	%xmm2, %xmm1
	mulsd	F_NU(%rsp), %xmm1
	addsd	16(%r11), %xmm1
	movsd	%xmm1, 16(%r11)

	/* Z-momentum. */
	movsd	0(%r8), %xmm1
	mulsd	24(%r8), %xmm1
	movsd	0(%r9), %xmm2
	mulsd	24(%r9), %xmm2
	subsd	%xmm2, %xmm1
	mulsd	F_NU(%rsp), %xmm1
	addsd	24(%r11), %xmm1
	movsd	%xmm1, 24(%r11)

	/* Total energy of cell A. */
	movsd	8(%r8), %xmm1
	mulsd	%xmm1, %xmm1
	movsd	16(%r8), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	24(%r8), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	mulsd	0(%r8), %xmm1
	mulsd	.LC_half(%rip), %xmm1
	addsd	48(%r8), %xmm1

	/* Total energy of cell B. */
	movsd	8(%r9), %xmm3
	mulsd	%xmm3, %xmm3
	movsd	16(%r9), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm3
	movsd	24(%r9), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm3
	mulsd	0(%r9), %xmm3
	mulsd	.LC_half(%rip), %xmm3
	addsd	48(%r9), %xmm3

	subsd	%xmm3, %xmm1
	mulsd	F_NU(%rsp), %xmm1
	addsd	32(%r11), %xmm1
	movsd	%xmm1, 32(%r11)

.Ladvance_cell:
	movq	F_RIGHT(%rsp), %rax
	movq	%rax, F_PREV(%rsp)
	movq	F_RIGHT+8(%rsp), %rax
	movq	%rax, F_PREV+8(%rsp)
	movq	F_RIGHT+16(%rsp), %rax
	movq	%rax, F_PREV+16(%rsp)
	movq	F_RIGHT+24(%rsp), %rax
	movq	%rax, F_PREV+24(%rsp)
	movq	F_RIGHT+32(%rsp), %rax
	movq	%rax, F_PREV+32(%rsp)
	movq	F_RIGHT+40(%rsp), %rax
	movq	%rax, F_PREV+40(%rsp)
	movq	F_RIGHT+48(%rsp), %rax
	movq	%rax, F_PREV+48(%rsp)

	cmpq	%rbp, %r15
	je	.Ldone
	incq	%r15
	addq	$56, %r14
	jmp	.Lcell_loop

.Ldone:
	addq	$FRAME_SIZE, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size spark_faceflux, .-spark_faceflux

	.section .rodata
	.p2align 4
.LC_abs_mask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.LC_one:
	.double	1.0
.LC_half:
	.double	0.5
.LC_quarter:
	.double	0.25
.LC_three:
	.double	3.0
.LC_four:
	.double	4.0
.LC_five:
	.double	5.0
.LC_six:
	.double	6.0
.LC_seven:
	.double	7.0
.LC_eleven:
	.double	11.0
.LC_13_12:
	.double	1.0833333333333333333
.LC_beta_floor:
	.double	1.0e-99
.LC_epsilon:
	.double	1.0e-36
.LC_085:
	.double	0.85
.LC_075:
	.double	0.75
.LC_w1:
	.double	0.1
.LC_w2:
	.double	0.6
.LC_w3:
	.double	0.3

	.section .note.GNU-stack,"",@progbits
