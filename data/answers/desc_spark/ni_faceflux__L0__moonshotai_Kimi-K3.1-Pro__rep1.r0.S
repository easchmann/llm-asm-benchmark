	.equ	L_TINY,       0
	.equ	L_SMALLDENS,  8
	.equ	L_SMALLPRES,  16
	.equ	L_CVISC,      24
	.equ	L_HYBRID,     32
	.equ	L_F,          40
	.equ	L_OUT,        48
	.equ	L_HLL,        56
	.equ	L_QM,         64
	.equ	L_QP,         120
	.equ	L_PREVP,      176
	.equ	L_UL,         232
	.equ	L_UR,         272
	.equ	L_FL,         312
	.equ	L_FR,         352
	.equ	L_US,         392
	.equ	L_SL,         432
	.equ	L_SR,         440
	.equ	L_CONTACT,    448
	.equ	L_PSTAR,      456
	.equ	L_BOUND,      464
	.equ	L_NU,         472
	.equ	L_BCELL,      480
	.equ	L_CP1,        488
	.equ	L_CP2,        496
	.equ	L_CP3,        504
	.equ	L_CM1,        512
	.equ	L_CM2,        520
	.equ	L_CM3,        528
	.equ	FRAME_SIZE,   584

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
	subq	$FRAME_SIZE, %rsp

	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%r8, %r15
	movq	%rcx, L_HYBRID(%rsp)
	movsd	%xmm0, L_TINY(%rsp)
	movsd	%xmm1, L_SMALLDENS(%rsp)
	movsd	%xmm2, L_SMALLPRES(%rsp)
	movsd	%xmm3, L_CVISC(%rsp)

	movq	$-1, %rbx

.Lcell_loop:
	/* r10 = &Q(c,0). */
	leaq	3(%rbx), %rax
	imulq	$56, %rax, %rax
	leaq	(%r13,%rax), %r10

	/* flattening(q,c) */
	movsd	88(%r10), %xmm0
	subsd	-24(%r10), %xmm0
	movsd	144(%r10), %xmm1
	subsd	-80(%r10), %xmm1
	andpd	.LC_ABS(%rip), %xmm0
	andpd	.LC_ABS(%rip), %xmm1
	maxsd	.LC_E99(%rip), %xmm1

	movsd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2
	movsd	40(%r10), %xmm4
	mulsd	32(%r10), %xmm4
	divsd	%xmm4, %xmm0

	movsd	.LC_085(%rip), %xmm3
	subsd	%xmm2, %xmm3
	divsd	.LC_01(%rip), %xmm3
	minsd	.LC_ONE(%rip), %xmm3
	maxsd	.LC_ZERO(%rip), %xmm3

	movsd	.LC_ONE(%rip), %xmm5
	movsd	64(%r10), %xmm6
	ucomisd	8(%r10), %xmm6
	jae	.Lno_compression

	movsd	.LC_075(%rip), %xmm4
	subsd	%xmm0, %xmm4
	divsd	.LC_HALF(%rip), %xmm4
	minsd	.LC_ONE(%rip), %xmm4
	maxsd	%xmm4, %xmm3
	movsd	%xmm3, %xmm5

.Lno_compression:
	minsd	.LC_ONE(%rip), %xmm5
	movsd	%xmm5, L_F(%rsp)

	/* Reconstruct all seven primitive variables. */
	xorl	%r11d, %r11d
.Lreconstruct_loop:
	movsd	-112(%r10,%r11,1), %xmm0
	movsd	-56(%r10,%r11,1), %xmm1
	movsd	(%r10,%r11,1), %xmm2
	movsd	56(%r10,%r11,1), %xmm3
	movsd	112(%r10,%r11,1), %xmm4

	/* cp1 = (2*s0 - 7*s1 + 11*s2)/6 */
	movsd	%xmm0, %xmm5
	addsd	%xmm5, %xmm5
	movsd	%xmm1, %xmm6
	mulsd	.LC_SEVEN(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movsd	%xmm2, %xmm6
	mulsd	.LC_ELEVEN(%rip), %xmm6
	addsd	%xmm6, %xmm5
	divsd	.LC_SIX(%rip), %xmm5
	movsd	%xmm5, L_CP1(%rsp)

	/* cp2 = (-s1 + 5*s2 + 2*s3)/6 */
	movsd	%xmm2, %xmm5
	mulsd	.LC_FIVE(%rip), %xmm5
	subsd	%xmm1, %xmm5
	movsd	%xmm3, %xmm6
	addsd	%xmm6, %xmm6
	addsd	%xmm6, %xmm5
	divsd	.LC_SIX(%rip), %xmm5
	movsd	%xmm5, L_CP2(%rsp)

	/* cp3 = (2*s2 + 5*s3 - s4)/6 */
	movsd	%xmm2, %xmm5
	addsd	%xmm5, %xmm5
	movsd	%xmm3, %xmm6
	mulsd	.LC_FIVE(%rip), %xmm6
	addsd	%xmm6, %xmm5
	subsd	%xmm4, %xmm5
	divsd	.LC_SIX(%rip), %xmm5
	movsd	%xmm5, L_CP3(%rsp)

	/* cm1 = (-s0 + 5*s1 + 2*s2)/6 */
	movsd	%xmm1, %xmm5
	mulsd	.LC_FIVE(%rip), %xmm5
	subsd	%xmm0, %xmm5
	movsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm6
	addsd	%xmm6, %xmm5
	divsd	.LC_SIX(%rip), %xmm5
	movsd	%xmm5, L_CM1(%rsp)

	/* cm2 = (2*s1 + 5*s2 - s3)/6 */
	movsd	%xmm1, %xmm5
	addsd	%xmm5, %xmm5
	movsd	%xmm2, %xmm6
	mulsd	.LC_FIVE(%rip), %xmm6
	addsd	%xmm6, %xmm5
	subsd	%xmm3, %xmm5
	divsd	.LC_SIX(%rip), %xmm5
	movsd	%xmm5, L_CM2(%rsp)

	/* cm3 = (11*s2 - 7*s3 + 2*s4)/6 */
	movsd	%xmm2, %xmm5
	mulsd	.LC_ELEVEN(%rip), %xmm5
	movsd	%xmm3, %xmm6
	mulsd	.LC_SEVEN(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movsd	%xmm4, %xmm6
	addsd	%xmm6, %xmm6
	addsd	%xmm6, %xmm5
	divsd	.LC_SIX(%rip), %xmm5
	movsd	%xmm5, L_CM3(%rsp)

	/* b1 */
	movsd	%xmm0, %xmm5
	movsd	%xmm1, %xmm6
	addsd	%xmm6, %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm2, %xmm5
	movsd	%xmm0, %xmm6
	movsd	%xmm1, %xmm7
	mulsd	.LC_FOUR(%rip), %xmm7
	subsd	%xmm7, %xmm6
	movsd	%xmm2, %xmm7
	mulsd	.LC_THREE(%rip), %xmm7
	addsd	%xmm7, %xmm6
	mulsd	%xmm5, %xmm5
	mulsd	.LC_13_12(%rip), %xmm5
	mulsd	%xmm6, %xmm6
	mulsd	.LC_QUARTER(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, %xmm12

	/* b2 */
	movsd	%xmm1, %xmm5
	movsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm3, %xmm5
	movsd	%xmm1, %xmm6
	subsd	%xmm3, %xmm6
	mulsd	%xmm5, %xmm5
	mulsd	.LC_13_12(%rip), %xmm5
	mulsd	%xmm6, %xmm6
	mulsd	.LC_QUARTER(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, %xmm13

	/* b3 */
	movsd	%xmm2, %xmm5
	movsd	%xmm3, %xmm6
	addsd	%xmm6, %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm4, %xmm5
	movsd	%xmm2, %xmm6
	mulsd	.LC_THREE(%rip), %xmm6
	movsd	%xmm3, %xmm7
	mulsd	.LC_FOUR(%rip), %xmm7
	subsd	%xmm7, %xmm6
	addsd	%xmm4, %xmm6
	mulsd	%xmm5, %xmm5
	mulsd	.LC_13_12(%rip), %xmm5
	mulsd	%xmm6, %xmm6
	mulsd	.LC_QUARTER(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, %xmm14

	movsd	%xmm12, %xmm15
	subsd	%xmm14, %xmm15
	andpd	.LC_ABS(%rip), %xmm15

	movsd	%xmm15, %xmm5
	movsd	%xmm12, %xmm6
	addsd	.LC_E36(%rip), %xmm6
	divsd	%xmm6, %xmm5
	addsd	.LC_ONE(%rip), %xmm5
	movsd	%xmm5, %xmm12

	movsd	%xmm15, %xmm5
	movsd	%xmm13, %xmm6
	addsd	.LC_E36(%rip), %xmm6
	divsd	%xmm6, %xmm5
	addsd	.LC_ONE(%rip), %xmm5
	movsd	%xmm5, %xmm13

	movsd	%xmm15, %xmm5
	movsd	%xmm14, %xmm6
	addsd	.LC_E36(%rip), %xmm6
	divsd	%xmm6, %xmm5
	addsd	.LC_ONE(%rip), %xmm5
	movsd	%xmm5, %xmm14

	/* Right-biased reconstructed value up. */
	movsd	%xmm12, %xmm5
	mulsd	.LC_01(%rip), %xmm5
	movsd	%xmm13, %xmm6
	mulsd	.LC_06(%rip), %xmm6
	movsd	%xmm14, %xmm7
	mulsd	.LC_03(%rip), %xmm7
	movsd	%xmm5, %xmm8
	addsd	%xmm6, %xmm8
	addsd	%xmm7, %xmm8

	movsd	%xmm5, %xmm9
	divsd	%xmm8, %xmm9
	mulsd	L_CP1(%rsp), %xmm9
	movsd	%xmm6, %xmm10
	divsd	%xmm8, %xmm10
	mulsd	L_CP2(%rsp), %xmm10
	addsd	%xmm10, %xmm9
	movsd	%xmm7, %xmm10
	divsd	%xmm8, %xmm10
	mulsd	L_CP3(%rsp), %xmm10
	addsd	%xmm10, %xmm9
	movsd	%xmm9, %xmm11

	/* Left-biased reconstructed value um. */
	movsd	%xmm12, %xmm5
	mulsd	.LC_03(%rip), %xmm5
	movsd	%xmm13, %xmm6
	mulsd	.LC_06(%rip), %xmm6
	movsd	%xmm14, %xmm7
	mulsd	.LC_01(%rip), %xmm7
	movsd	%xmm5, %xmm8
	addsd	%xmm6, %xmm8
	addsd	%xmm7, %xmm8

	movsd	%xmm5, %xmm9
	divsd	%xmm8, %xmm9
	mulsd	L_CM1(%rsp), %xmm9
	movsd	%xmm6, %xmm10
	divsd	%xmm8, %xmm10
	mulsd	L_CM2(%rsp), %xmm10
	addsd	%xmm10, %xmm9
	movsd	%xmm7, %xmm10
	divsd	%xmm8, %xmm10
	mulsd	L_CM3(%rsp), %xmm10
	addsd	%xmm10, %xmm9

	/* Apply flattening. */
	movsd	L_F(%rsp), %xmm5
	movsd	.LC_ONE(%rip), %xmm6
	subsd	%xmm5, %xmm6

	movsd	%xmm9, %xmm7
	mulsd	%xmm5, %xmm7
	movsd	%xmm2, %xmm8
	mulsd	%xmm6, %xmm8
	addsd	%xmm8, %xmm7

	movsd	%xmm11, %xmm9
	mulsd	%xmm5, %xmm9
	movsd	%xmm2, %xmm10
	mulsd	%xmm6, %xmm10
	addsd	%xmm10, %xmm9

	movsd	%xmm9, %xmm10
	subsd	%xmm2, %xmm10
	movsd	%xmm2, %xmm11
	subsd	%xmm7, %xmm11
	mulsd	%xmm11, %xmm10
	xorpd	%xmm8, %xmm8
	ucomisd	%xmm8, %xmm10
	jbe	.Lreconstruct_central

	movsd	%xmm7, L_QM(%rsp,%r11,1)
	movsd	%xmm9, L_QP(%rsp,%r11,1)
	jmp	.Lreconstruct_next

.Lreconstruct_central:
	movsd	%xmm2, L_QM(%rsp,%r11,1)
	movsd	%xmm2, L_QP(%rsp,%r11,1)

.Lreconstruct_next:
	addq	$8, %r11
	cmpq	$56, %r11
	jl	.Lreconstruct_loop

	movsd	L_QM(%rsp), %xmm0
	maxsd	L_SMALLDENS(%rsp), %xmm0
	movsd	%xmm0, L_QM(%rsp)
	movsd	L_QM+32(%rsp), %xmm0
	maxsd	L_SMALLPRES(%rsp), %xmm0
	movsd	%xmm0, L_QM+32(%rsp)
	movsd	L_QP(%rsp), %xmm0
	maxsd	L_SMALLDENS(%rsp), %xmm0
	movsd	%xmm0, L_QP(%rsp)
	movsd	L_QP+32(%rsp), %xmm0
	maxsd	L_SMALLPRES(%rsp), %xmm0
	movsd	%xmm0, L_QP+32(%rsp)

	testq	%rbx, %rbx
	js	.Lskip_flux

	/* Output address and HLL/HLLC selector. */
	imulq	$40, %rbx, %rax
	leaq	(%r15,%rax), %rax
	movq	%rax, L_OUT(%rsp)
	movq	$0, L_HLL(%rsp)
	cmpq	$0, L_HYBRID(%rsp)
	je	.Lhll_ready
	leaq	(%r14,%rbx,8), %rax
	cmpq	$0, (%rax)
	jne	.Lset_hll
	cmpq	$0, 8(%rax)
	je	.Lhll_ready
.Lset_hll:
	movq	$1, L_HLL(%rsp)
.Lhll_ready:

	/* Scale test. */
	leaq	L_PREVP(%rsp), %r10
	leaq	L_QM(%rsp), %r11
	movsd	(%r10), %xmm0
	minsd	(%r11), %xmm0
	minsd	32(%r10), %xmm0
	minsd	32(%r11), %xmm0
	ucomisd	L_TINY(%rsp), %xmm0
	jb	.Lriemann_zero

	/* Sound speeds and signal speeds. */
	movsd	40(%r10), %xmm1
	mulsd	32(%r10), %xmm1
	divsd	(%r10), %xmm1
	sqrtsd	%xmm1, %xmm1
	movsd	40(%r11), %xmm2
	mulsd	32(%r11), %xmm2
	divsd	(%r11), %xmm2
	sqrtsd	%xmm2, %xmm2

	movsd	8(%r10), %xmm4
	subsd	%xmm1, %xmm4
	movsd	8(%r11), %xmm5
	subsd	%xmm2, %xmm5
	minsd	%xmm5, %xmm4
	movsd	%xmm4, L_SL(%rsp)

	movsd	8(%r10), %xmm4
	addsd	%xmm1, %xmm4
	movsd	8(%r11), %xmm5
	addsd	%xmm2, %xmm5
	maxsd	%xmm5, %xmm4
	movsd	%xmm4, L_SR(%rsp)

	/* Form conservative states and physical fluxes for both sides. */
	xorl	%r11d, %r11d
.Lcons_phys_loop:
	testq	%r11, %r11
	jne	.Lcons_phys_right
	leaq	L_PREVP(%rsp), %r10
	leaq	L_UL(%rsp), %r8
	leaq	L_FL(%rsp), %r9
	jmp	.Lcons_phys_compute
.Lcons_phys_right:
	leaq	L_QM(%rsp), %r10
	leaq	L_UR(%rsp), %r8
	leaq	L_FR(%rsp), %r9

.Lcons_phys_compute:
	movsd	(%r10), %xmm0
	movsd	8(%r10), %xmm1
	movsd	16(%r10), %xmm2
	movsd	24(%r10), %xmm3
	movsd	32(%r10), %xmm4

	movsd	%xmm0, (%r8)
	movsd	%xmm0, %xmm5
	mulsd	%xmm1, %xmm5
	movsd	%xmm5, 8(%r8)
	movsd	%xmm0, %xmm6
	mulsd	%xmm2, %xmm6
	movsd	%xmm6, 16(%r8)
	movsd	%xmm0, %xmm7
	mulsd	%xmm3, %xmm7
	movsd	%xmm7, 24(%r8)

	movsd	%xmm1, %xmm8
	mulsd	%xmm1, %xmm8
	movsd	%xmm2, %xmm9
	mulsd	%xmm2, %xmm9
	addsd	%xmm9, %xmm8
	movsd	%xmm3, %xmm9
	mulsd	%xmm3, %xmm9
	addsd	%xmm9, %xmm8
	movsd	%xmm0, %xmm10
	mulsd	.LC_HALF(%rip), %xmm10
	mulsd	%xmm8, %xmm10
	addsd	48(%r10), %xmm10
	movsd	%xmm10, 32(%r8)

	movsd	(%r8), %xmm5
	mulsd	%xmm1, %xmm5
	movsd	%xmm5, (%r9)
	movsd	8(%r8), %xmm5
	mulsd	%xmm1, %xmm5
	addsd	%xmm4, %xmm5
	movsd	%xmm5, 8(%r9)
	movsd	16(%r8), %xmm5
	mulsd	%xmm1, %xmm5
	movsd	%xmm5, 16(%r9)
	movsd	24(%r8), %xmm5
	mulsd	%xmm1, %xmm5
	movsd	%xmm5, 24(%r9)
	movsd	32(%r8), %xmm5
	addsd	%xmm4, %xmm5
	mulsd	%xmm1, %xmm5
	movsd	%xmm5, 32(%r9)

	incq	%r11
	cmpq	$2, %r11
	jl	.Lcons_phys_loop

	cmpq	$0, L_HLL(%rsp)
	jne	.Lhll_decide

	/* HLLC supersonic cases. */
	movsd	L_SL(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jae	.Lcopy_fl
	movsd	L_SR(%rsp), %xmm0
	ucomisd	%xmm1, %xmm0
	jb	.Lcopy_fr
	jmp	.Lstar_setup

.Lhll_decide:
	movsd	L_SL(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	ja	.Lcopy_fl
	movsd	L_SR(%rsp), %xmm0
	ucomisd	%xmm1, %xmm0
	jb	.Lcopy_fr
	jmp	.Lhll_flux

.Lstar_setup:
	/* Contact speed and star pressure. */
	leaq	L_PREVP(%rsp), %r10
	leaq	L_QM(%rsp), %r11

	movsd	L_SL(%rsp), %xmm0
	subsd	8(%r10), %xmm0
	mulsd	(%r10), %xmm0
	movsd	L_SR(%rsp), %xmm1
	subsd	8(%r11), %xmm1
	mulsd	(%r11), %xmm1

	movsd	%xmm1, %xmm2
	mulsd	8(%r11), %xmm2
	movsd	%xmm0, %xmm3
	mulsd	8(%r10), %xmm3
	subsd	%xmm3, %xmm2
	addsd	32(%r10), %xmm2
	subsd	32(%r11), %xmm2
	movsd	%xmm1, %xmm3
	subsd	%xmm0, %xmm3
	divsd	%xmm3, %xmm2
	movsd	%xmm2, L_CONTACT(%rsp)

	movsd	%xmm2, %xmm3
	subsd	8(%r10), %xmm3
	mulsd	%xmm0, %xmm3
	addsd	32(%r10), %xmm3
	movsd	%xmm3, L_PSTAR(%rsp)

	xorpd	%xmm4, %xmm4
	ucomisd	%xmm4, %xmm2
	jb	.Lstar_right

	leaq	L_PREVP(%rsp), %r10
	leaq	L_UL(%rsp), %r8
	leaq	L_FL(%rsp), %r9
	movsd	L_SL(%rsp), %xmm0
	jmp	.Lstar_selected

.Lstar_right:
	leaq	L_QM(%rsp), %r10
	leaq	L_UR(%rsp), %r8
	leaq	L_FR(%rsp), %r9
	movsd	L_SR(%rsp), %xmm0

.Lstar_selected:
	movsd	%xmm0, L_BOUND(%rsp)
	movsd	8(%r10), %xmm1
	movsd	%xmm0, %xmm2
	subsd	%xmm1, %xmm2
	movsd	%xmm0, %xmm3
	subsd	L_CONTACT(%rsp), %xmm3

	movsd	(%r10), %xmm4
	mulsd	%xmm2, %xmm4
	divsd	%xmm3, %xmm4
	movsd	%xmm4, L_US(%rsp)

	movsd	16(%r8), %xmm4
	mulsd	%xmm2, %xmm4
	divsd	%xmm3, %xmm4
	movsd	%xmm4, L_US+16(%rsp)

	movsd	24(%r8), %xmm4
	mulsd	%xmm2, %xmm4
	divsd	%xmm3, %xmm4
	movsd	%xmm4, L_US+24(%rsp)

	movsd	L_US(%rsp), %xmm4
	mulsd	L_CONTACT(%rsp), %xmm4
	movsd	%xmm4, L_US+8(%rsp)

	movsd	32(%r8), %xmm4
	mulsd	%xmm2, %xmm4
	movsd	L_PSTAR(%rsp), %xmm5
	mulsd	L_CONTACT(%rsp), %xmm5
	addsd	%xmm5, %xmm4
	movsd	32(%r10), %xmm5
	mulsd	%xmm1, %xmm5
	subsd	%xmm5, %xmm4
	divsd	%xmm3, %xmm4
	movsd	%xmm4, L_US+32(%rsp)

	movq	L_OUT(%rsp), %r10
	xorl	%r11d, %r11d
.Lstar_flux_loop:
	movsd	L_US(%rsp,%r11,1), %xmm1
	subsd	(%r8,%r11,1), %xmm1
	mulsd	L_BOUND(%rsp), %xmm1
	movsd	(%r9,%r11,1), %xmm0
	addsd	%xmm1, %xmm0
	movsd	%xmm0, (%r10,%r11,1)
	addq	$8, %r11
	cmpq	$40, %r11
	jl	.Lstar_flux_loop
	jmp	.Lafter_riemann

.Lhll_flux:
	movsd	L_SR(%rsp), %xmm8
	mulsd	L_SL(%rsp), %xmm8
	movsd	L_SR(%rsp), %xmm9
	subsd	L_SL(%rsp), %xmm9
	movq	L_OUT(%rsp), %r10
	xorl	%r11d, %r11d
.Lhll_flux_loop:
	movsd	L_SR(%rsp), %xmm0
	mulsd	L_FL(%rsp,%r11,1), %xmm0
	movsd	L_SL(%rsp), %xmm1
	mulsd	L_FR(%rsp,%r11,1), %xmm1
	subsd	%xmm1, %xmm0
	movsd	L_UR(%rsp,%r11,1), %xmm2
	subsd	L_UL(%rsp,%r11,1), %xmm2
	mulsd	%xmm8, %xmm2
	addsd	%xmm2, %xmm0
	divsd	%xmm9, %xmm0
	movsd	%xmm0, (%r10,%r11,1)
	addq	$8, %r11
	cmpq	$40, %r11
	jl	.Lhll_flux_loop
	jmp	.Lafter_riemann

.Lcopy_fl:
	leaq	L_FL(%rsp), %r8
	jmp	.Lcopy_selected_flux
.Lcopy_fr:
	leaq	L_FR(%rsp), %r8
.Lcopy_selected_flux:
	movq	L_OUT(%rsp), %r9
	xorl	%r11d, %r11d
.Lcopy_flux_loop:
	movsd	(%r8,%r11,1), %xmm0
	movsd	%xmm0, (%r9,%r11,1)
	addq	$8, %r11
	cmpq	$40, %r11
	jl	.Lcopy_flux_loop
	jmp	.Lafter_riemann

.Lriemann_zero:
	movq	L_OUT(%rsp), %r9
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, (%r9)
	movsd	%xmm0, 8(%r9)
	movsd	%xmm0, 16(%r9)
	movsd	%xmm0, 24(%r9)
	movsd	%xmm0, 32(%r9)

.Lafter_riemann:
	/* Optional artificial viscosity. */
	movsd	L_CVISC(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	je	.Lafter_visc

	leaq	3(%rbx), %rax
	imulq	$56, %rax, %rax
	leaq	(%r13,%rax), %r10
	movq	%r10, L_BCELL(%rsp)

	movsd	-48(%r10), %xmm0
	subsd	8(%r10), %xmm0
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0
	mulsd	L_CVISC(%rsp), %xmm0
	movsd	%xmm0, L_NU(%rsp)

	/* Reuse UL and UR for the conservative states of the original cells. */
	xorl	%r11d, %r11d
.Lvisc_cons_loop:
	movq	L_BCELL(%rsp), %r10
	testq	%r11, %r11
	jne	.Lvisc_cons_right
	subq	$56, %r10
	leaq	L_UL(%rsp), %r8
	jmp	.Lvisc_cons_compute
.Lvisc_cons_right:
	leaq	L_UR(%rsp), %r8

.Lvisc_cons_compute:
	movsd	(%r10), %xmm0
	movsd	8(%r10), %xmm1
	movsd	16(%r10), %xmm2
	movsd	24(%r10), %xmm3
	movsd	%xmm0, (%r8)
	movsd	%xmm0, %xmm4
	mulsd	%xmm1, %xmm4
	movsd	%xmm4, 8(%r8)
	movsd	%xmm0, %xmm4
	mulsd	%xmm2, %xmm4
	movsd	%xmm4, 16(%r8)
	movsd	%xmm0, %xmm4
	mulsd	%xmm3, %xmm4
	movsd	%xmm4, 24(%r8)

	movsd	%xmm1, %xmm4
	mulsd	%xmm1, %xmm4
	movsd	%xmm2, %xmm5
	mulsd	%xmm2, %xmm5
	addsd	%xmm5, %xmm4
	movsd	%xmm3, %xmm5
	mulsd	%xmm3, %xmm5
	addsd	%xmm5, %xmm4
	mulsd	.LC_HALF(%rip), %xmm0
	mulsd	%xmm4, %xmm0
	addsd	48(%r10), %xmm0
	movsd	%xmm0, 32(%r8)

	incq	%r11
	cmpq	$2, %r11
	jl	.Lvisc_cons_loop

	movq	L_OUT(%rsp), %r9
	xorl	%r11d, %r11d
.Lvisc_flux_loop:
	movsd	L_UL(%rsp,%r11,1), %xmm0
	subsd	L_UR(%rsp,%r11,1), %xmm0
	mulsd	L_NU(%rsp), %xmm0
	movsd	(%r9,%r11,1), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%r9,%r11,1)
	addq	$8, %r11
	cmpq	$40, %r11
	jl	.Lvisc_flux_loop

.Lafter_visc:
.Lskip_flux:
	/* prevp = qp */
	xorl	%r11d, %r11d
.Lcopy_prevp_loop:
	movsd	L_QP(%rsp,%r11,1), %xmm0
	movsd	%xmm0, L_PREVP(%rsp,%r11,1)
	addq	$8, %r11
	cmpq	$56, %r11
	jl	.Lcopy_prevp_loop

	incq	%rbx
	cmpq	%r12, %rbx
	jle	.Lcell_loop

	addq	$FRAME_SIZE, %rsp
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
.LC_ABS:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff

	.p2align	3
.LC_ZERO:
	.double	0.0
.LC_ONE:
	.double	1.0
.LC_HALF:
	.double	0.5
.LC_THREE:
	.double	3.0
.LC_FOUR:
	.double	4.0
.LC_FIVE:
	.double	5.0
.LC_SIX:
	.double	6.0
.LC_SEVEN:
	.double	7.0
.LC_ELEVEN:
	.double	11.0
.LC_13_12:
	.double	1.0833333333333333333333333333333333
.LC_QUARTER:
	.double	0.25
.LC_01:
	.double	0.1
.LC_03:
	.double	0.3
.LC_06:
	.double	0.6
.LC_075:
	.double	0.75
.LC_085:
	.double	0.85
.LC_E99:
	.double	1e-99
.LC_E36:
	.double	1e-36

	.section	.note.GNU-stack,"",@progbits
