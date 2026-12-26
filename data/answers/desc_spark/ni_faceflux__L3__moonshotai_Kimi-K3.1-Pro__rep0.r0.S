	.equ	L_TINY,       -48
	.equ	L_SMALLDENS,  -56
	.equ	L_SMALLPRES,  -64
	.equ	L_CVISC,      -72
	.equ	L_HYBRID,     -80
	.equ	L_FLAT,       -88
	.equ	L_W1,         -96
	.equ	L_W2,        -104
	.equ	L_W3,        -112
	.equ	L_R1,        -120
	.equ	L_R2,        -128
	.equ	L_R3,        -136
	.equ	L_L1,        -144
	.equ	L_L2,        -152
	.equ	L_L3,        -160
	.equ	L_SL,        -208
	.equ	L_SR,        -216
	.equ	L_RHOL,      -224
	.equ	L_RHOR,      -232
	.equ	L_UL,        -240
	.equ	L_UR,        -248
	.equ	L_PS,        -272
	.equ	L_QS,        -280
	.equ	L_S,         -288
	.equ	L_ML,        -296
	.equ	L_MR,        -304
	.equ	L_UCL,       -352
	.equ	L_UCR,       -392
	.equ	L_FL,        -432
	.equ	L_FR,        -472
	.equ	L_STAR,      -512
	.equ	L_VUA,       -552
	.equ	L_VUB,       -592
	.equ	L_K,         -624
	.equ	L_D,         -632
	.equ	L_NU,        -640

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

	movq	%rdi, %r14
	movq	%rsi, %r12
	movq	%rdx, %rbx
	movq	%r8, %r13

	movq	%r14, %rax
	addq	$2, %rax
	imulq	$112, %rax, %rax
	addq	$776, %rax
	subq	%rax, %rsp
	movq	%rsp, %r15

	movq	%rcx, L_HYBRID(%rbp)
	movsd	%xmm0, L_TINY(%rbp)
	movsd	%xmm1, L_SMALLDENS(%rbp)
	movsd	%xmm2, L_SMALLPRES(%rbp)
	movsd	%xmm3, L_CVISC(%rbp)

	leaq	112(%r12), %rdi
	movq	%r15, %r10
	movq	%r14, %r9
	addq	$2, %r9

.Lcell_loop:
	movsd	88(%rdi), %xmm0
	subsd	-24(%rdi), %xmm0
	andpd	.L_abs_mask(%rip), %xmm0
	movapd	%xmm0, %xmm1

	movsd	144(%rdi), %xmm2
	subsd	-80(%rdi), %xmm2
	andpd	.L_abs_mask(%rip), %xmm2
	maxsd	.L_c_den_min(%rip), %xmm2
	divsd	%xmm2, %xmm0

	movsd	40(%rdi), %xmm2
	mulsd	32(%rdi), %xmm2
	movapd	%xmm1, %xmm3
	divsd	%xmm2, %xmm3

	movsd	64(%rdi), %xmm4
	comisd	8(%rdi), %xmm4
	jae	.Lflat_one

	movsd	.L_c_085(%rip), %xmm5
	subsd	%xmm0, %xmm5
	divsd	.L_c_010(%rip), %xmm5
	xorpd	%xmm6, %xmm6
	maxsd	%xmm6, %xmm5
	minsd	.L_c_one(%rip), %xmm5

	movsd	.L_c_075(%rip), %xmm6
	subsd	%xmm3, %xmm6
	divsd	.L_c_050(%rip), %xmm6
	minsd	.L_c_one(%rip), %xmm6
	maxsd	%xmm6, %xmm5
	minsd	.L_c_one(%rip), %xmm5
	movsd	%xmm5, L_FLAT(%rbp)
	jmp	.Lflat_done

.Lflat_one:
	movsd	.L_c_one(%rip), %xmm5
	movsd	%xmm5, L_FLAT(%rbp)

.Lflat_done:
	xorl	%r11d, %r11d

.Lvariable_loop:
	movsd	-112(%rdi,%r11), %xmm0
	movsd	-56(%rdi,%r11), %xmm1
	movsd	0(%rdi,%r11), %xmm2
	movsd	56(%rdi,%r11), %xmm3
	movsd	112(%rdi,%r11), %xmm4

	/* b1 */
	movapd	%xmm0, %xmm5
	movapd	%xmm1, %xmm6
	addsd	%xmm6, %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm2, %xmm5
	mulsd	%xmm5, %xmm5
	mulsd	.L_c_13_12(%rip), %xmm5

	movapd	%xmm0, %xmm6
	movapd	%xmm1, %xmm7
	addsd	%xmm7, %xmm7
	addsd	%xmm7, %xmm7
	subsd	%xmm7, %xmm6
	movapd	%xmm2, %xmm7
	addsd	%xmm2, %xmm7
	addsd	%xmm2, %xmm7
	addsd	%xmm7, %xmm6
	mulsd	%xmm6, %xmm6
	mulsd	.L_c_quarter(%rip), %xmm6
	addsd	%xmm6, %xmm5

	/* b2 */
	movapd	%xmm1, %xmm8
	movapd	%xmm2, %xmm6
	addsd	%xmm6, %xmm6
	subsd	%xmm6, %xmm8
	addsd	%xmm3, %xmm8
	mulsd	%xmm8, %xmm8
	mulsd	.L_c_13_12(%rip), %xmm8

	movapd	%xmm1, %xmm6
	subsd	%xmm3, %xmm6
	mulsd	%xmm6, %xmm6
	mulsd	.L_c_quarter(%rip), %xmm6
	addsd	%xmm6, %xmm8

	/* b3 */
	movapd	%xmm2, %xmm9
	movapd	%xmm3, %xmm6
	addsd	%xmm6, %xmm6
	subsd	%xmm6, %xmm9
	addsd	%xmm4, %xmm9
	mulsd	%xmm9, %xmm9
	mulsd	.L_c_13_12(%rip), %xmm9

	movapd	%xmm2, %xmm6
	addsd	%xmm2, %xmm6
	addsd	%xmm2, %xmm6
	movapd	%xmm3, %xmm7
	addsd	%xmm7, %xmm7
	addsd	%xmm7, %xmm7
	subsd	%xmm7, %xmm6
	addsd	%xmm4, %xmm6
	mulsd	%xmm6, %xmm6
	mulsd	.L_c_quarter(%rip), %xmm6
	addsd	%xmm6, %xmm9

	movapd	%xmm5, %xmm10
	subsd	%xmm9, %xmm10
	andpd	.L_abs_mask(%rip), %xmm10

	movapd	%xmm10, %xmm11
	movapd	%xmm5, %xmm12
	addsd	.L_c_eps(%rip), %xmm12
	divsd	%xmm12, %xmm11
	addsd	.L_c_one(%rip), %xmm11
	mulsd	.L_c_d01(%rip), %xmm11
	movsd	%xmm11, L_W1(%rbp)

	movapd	%xmm10, %xmm11
	movapd	%xmm8, %xmm12
	addsd	.L_c_eps(%rip), %xmm12
	divsd	%xmm12, %xmm11
	addsd	.L_c_one(%rip), %xmm11
	mulsd	.L_c_d06(%rip), %xmm11
	movsd	%xmm11, L_W2(%rbp)

	movapd	%xmm10, %xmm11
	movapd	%xmm9, %xmm12
	addsd	.L_c_eps(%rip), %xmm12
	divsd	%xmm12, %xmm11
	addsd	.L_c_one(%rip), %xmm11
	mulsd	.L_c_d03(%rip), %xmm11
	movsd	%xmm11, L_W3(%rbp)

	/* Right-face candidates. */
	movapd	%xmm0, %xmm5
	addsd	%xmm5, %xmm5
	movapd	%xmm1, %xmm6
	mulsd	.L_c_seven(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movapd	%xmm2, %xmm6
	mulsd	.L_c_eleven(%rip), %xmm6
	addsd	%xmm6, %xmm5
	mulsd	.L_c_inv6(%rip), %xmm5
	movsd	%xmm5, L_R1(%rbp)

	xorpd	%xmm5, %xmm5
	subsd	%xmm1, %xmm5
	movapd	%xmm2, %xmm6
	mulsd	.L_c_five(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movapd	%xmm3, %xmm6
	addsd	%xmm6, %xmm6
	addsd	%xmm6, %xmm5
	mulsd	.L_c_inv6(%rip), %xmm5
	movsd	%xmm5, L_R2(%rbp)

	movapd	%xmm2, %xmm5
	addsd	%xmm5, %xmm5
	movapd	%xmm3, %xmm6
	mulsd	.L_c_five(%rip), %xmm6
	addsd	%xmm6, %xmm5
	subsd	%xmm4, %xmm5
	mulsd	.L_c_inv6(%rip), %xmm5
	movsd	%xmm5, L_R3(%rbp)

	/* Left-face candidates. */
	xorpd	%xmm5, %xmm5
	subsd	%xmm0, %xmm5
	movapd	%xmm1, %xmm6
	mulsd	.L_c_five(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movapd	%xmm2, %xmm6
	addsd	%xmm6, %xmm6
	addsd	%xmm6, %xmm5
	mulsd	.L_c_inv6(%rip), %xmm5
	movsd	%xmm5, L_L1(%rbp)

	movapd	%xmm1, %xmm5
	addsd	%xmm5, %xmm5
	movapd	%xmm2, %xmm6
	mulsd	.L_c_five(%rip), %xmm6
	addsd	%xmm6, %xmm5
	subsd	%xmm3, %xmm5
	mulsd	.L_c_inv6(%rip), %xmm5
	movsd	%xmm5, L_L2(%rbp)

	movapd	%xmm2, %xmm5
	mulsd	.L_c_eleven(%rip), %xmm5
	movapd	%xmm3, %xmm6
	mulsd	.L_c_seven(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movapd	%xmm4, %xmm6
	addsd	%xmm6, %xmm6
	addsd	%xmm6, %xmm5
	mulsd	.L_c_inv6(%rip), %xmm5
	movsd	%xmm5, L_L3(%rbp)

	/* Normalized right-face value. */
	movsd	L_W1(%rbp), %xmm5
	mulsd	L_R1(%rbp), %xmm5
	movsd	L_W2(%rbp), %xmm6
	mulsd	L_R2(%rbp), %xmm6
	addsd	%xmm6, %xmm5
	movsd	L_W3(%rbp), %xmm7
	mulsd	L_R3(%rbp), %xmm7
	addsd	%xmm7, %xmm5
	movsd	L_W1(%rbp), %xmm8
	addsd	L_W2(%rbp), %xmm8
	addsd	L_W3(%rbp), %xmm8
	divsd	%xmm8, %xmm5

	/* Normalized left-face value. */
	movsd	L_W1(%rbp), %xmm6
	mulsd	.L_c_three(%rip), %xmm6
	movsd	L_W2(%rbp), %xmm7
	movsd	L_W3(%rbp), %xmm8
	divsd	.L_c_three(%rip), %xmm8
	movapd	%xmm6, %xmm9
	addsd	%xmm7, %xmm9
	addsd	%xmm8, %xmm9
	mulsd	L_L1(%rbp), %xmm6
	mulsd	L_L2(%rbp), %xmm7
	mulsd	L_L3(%rbp), %xmm8
	addsd	%xmm7, %xmm6
	addsd	%xmm8, %xmm6
	divsd	%xmm9, %xmm6

	/* Flattening mixture. */
	movsd	L_FLAT(%rbp), %xmm7
	movsd	.L_c_one(%rip), %xmm8
	subsd	%xmm7, %xmm8

	movapd	%xmm7, %xmm9
	mulsd	%xmm5, %xmm9
	movapd	%xmm8, %xmm10
	mulsd	%xmm2, %xmm10
	addsd	%xmm10, %xmm9

	movapd	%xmm7, %xmm11
	mulsd	%xmm6, %xmm11
	movapd	%xmm8, %xmm12
	mulsd	%xmm2, %xmm12
	addsd	%xmm12, %xmm11

	movapd	%xmm9, %xmm5
	subsd	%xmm2, %xmm5
	movapd	%xmm2, %xmm6
	subsd	%xmm11, %xmm6
	mulsd	%xmm6, %xmm5
	xorpd	%xmm6, %xmm6
	comisd	%xmm6, %xmm5
	jbe	.Lconstant_reconstruction

	movsd	%xmm11, 0(%r10,%r11)
	movsd	%xmm9, 56(%r10,%r11)
	jmp	.Lnext_variable

.Lconstant_reconstruction:
	movsd	%xmm2, 0(%r10,%r11)
	movsd	%xmm2, 56(%r10,%r11)

.Lnext_variable:
	addq	$8, %r11
	cmpq	$56, %r11
	jne	.Lvariable_loop

	movsd	0(%r10), %xmm0
	maxsd	L_SMALLDENS(%rbp), %xmm0
	movsd	%xmm0, 0(%r10)
	movsd	56(%r10), %xmm0
	maxsd	L_SMALLDENS(%rbp), %xmm0
	movsd	%xmm0, 56(%r10)
	movsd	32(%r10), %xmm0
	maxsd	L_SMALLPRES(%rbp), %xmm0
	movsd	%xmm0, 32(%r10)
	movsd	88(%r10), %xmm0
	maxsd	L_SMALLPRES(%rbp), %xmm0
	movsd	%xmm0, 88(%r10)

	addq	$56, %rdi
	addq	$112, %r10
	decq	%r9
	jne	.Lcell_loop

	leaq	56(%r15), %r9
	leaq	112(%r12), %rsi
	movq	%r13, %rdi
	movq	%rbx, %rdx
	movq	%r14, %rcx
	incq	%rcx

.Lface_loop:
	leaq	56(%r9), %r10

	movsd	0(%r9), %xmm0
	minsd	0(%r10), %xmm0
	minsd	32(%r9), %xmm0
	minsd	32(%r10), %xmm0
	comisd	L_TINY(%rbp), %xmm0
	jb	.Lzero_flux

	/* Davis wave-speed estimates. */
	movsd	0(%r9), %xmm0
	movsd	%xmm0, L_RHOL(%rbp)
	movsd	8(%r9), %xmm1
	movsd	%xmm1, L_UL(%rbp)
	movsd	40(%r9), %xmm2
	mulsd	32(%r9), %xmm2
	divsd	%xmm0, %xmm2
	sqrtsd	%xmm2, %xmm2
	movapd	%xmm1, %xmm3
	subsd	%xmm2, %xmm3
	movapd	%xmm1, %xmm4
	addsd	%xmm2, %xmm4

	movsd	0(%r10), %xmm5
	movsd	%xmm5, L_RHOR(%rbp)
	movsd	8(%r10), %xmm6
	movsd	%xmm6, L_UR(%rbp)
	movsd	40(%r10), %xmm7
	mulsd	32(%r10), %xmm7
	divsd	%xmm5, %xmm7
	sqrtsd	%xmm7, %xmm7
	movapd	%xmm6, %xmm8
	subsd	%xmm7, %xmm8
	minsd	%xmm8, %xmm3
	movapd	%xmm6, %xmm8
	addsd	%xmm7, %xmm8
	maxsd	%xmm8, %xmm4
	movsd	%xmm3, L_SL(%rbp)
	movsd	%xmm4, L_SR(%rbp)

	/* Left conserved vector and physical flux. */
	movsd	L_RHOL(%rbp), %xmm0
	movsd	%xmm0, L_UCL(%rbp)
	movsd	L_UL(%rbp), %xmm1
	movapd	%xmm0, %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, L_UCL+8(%rbp)
	movsd	%xmm2, L_FL(%rbp)
	movapd	%xmm2, %xmm3
	mulsd	%xmm1, %xmm3
	addsd	32(%r9), %xmm3
	movsd	%xmm3, L_FL+8(%rbp)

	movsd	16(%r9), %xmm4
	mulsd	%xmm0, %xmm4
	movsd	%xmm4, L_UCL+16(%rbp)
	movapd	%xmm4, %xmm5
	mulsd	%xmm1, %xmm5
	movsd	%xmm5, L_FL+16(%rbp)

	movsd	24(%r9), %xmm4
	mulsd	%xmm0, %xmm4
	movsd	%xmm4, L_UCL+24(%rbp)
	movapd	%xmm4, %xmm5
	mulsd	%xmm1, %xmm5
	movsd	%xmm5, L_FL+24(%rbp)

	movapd	%xmm1, %xmm5
	mulsd	%xmm1, %xmm5
	movsd	16(%r9), %xmm6
	mulsd	%xmm6, %xmm6
	addsd	%xmm6, %xmm5
	movsd	24(%r9), %xmm6
	mulsd	%xmm6, %xmm6
	addsd	%xmm6, %xmm5
	mulsd	%xmm0, %xmm5
	mulsd	.L_c_half(%rip), %xmm5
	addsd	48(%r9), %xmm5
	movsd	%xmm5, L_UCL+32(%rbp)
	movapd	%xmm5, %xmm6
	addsd	32(%r9), %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, L_FL+32(%rbp)

	/* Right conserved vector and physical flux. */
	movsd	L_RHOR(%rbp), %xmm0
	movsd	%xmm0, L_UCR(%rbp)
	movsd	L_UR(%rbp), %xmm1
	movapd	%xmm0, %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, L_UCR+8(%rbp)
	movsd	%xmm2, L_FR(%rbp)
	movapd	%xmm2, %xmm3
	mulsd	%xmm1, %xmm3
	addsd	32(%r10), %xmm3
	movsd	%xmm3, L_FR+8(%rbp)

	movsd	16(%r10), %xmm4
	mulsd	%xmm0, %xmm4
	movsd	%xmm4, L_UCR+16(%rbp)
	movapd	%xmm4, %xmm5
	mulsd	%xmm1, %xmm5
	movsd	%xmm5, L_FR+16(%rbp)

	movsd	24(%r10), %xmm4
	mulsd	%xmm0, %xmm4
	movsd	%xmm4, L_UCR+24(%rbp)
	movapd	%xmm4, %xmm5
	mulsd	%xmm1, %xmm5
	movsd	%xmm5, L_FR+24(%rbp)

	movapd	%xmm1, %xmm5
	mulsd	%xmm1, %xmm5
	movsd	16(%r10), %xmm6
	mulsd	%xmm6, %xmm6
	addsd	%xmm6, %xmm5
	movsd	24(%r10), %xmm6
	mulsd	%xmm6, %xmm6
	addsd	%xmm6, %xmm5
	mulsd	%xmm0, %xmm5
	mulsd	.L_c_half(%rip), %xmm5
	addsd	48(%r10), %xmm5
	movsd	%xmm5, L_UCR+32(%rbp)
	movapd	%xmm5, %xmm6
	addsd	32(%r10), %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, L_FR+32(%rbp)

	movq	L_HYBRID(%rbp), %rax
	testq	%rax, %rax
	je	.Lhllc_start
	movq	(%rdx), %rax
	orq	8(%rdx), %rax
	testq	%rax, %rax
	je	.Lhllc_start

	movsd	L_SL(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	ja	.Lcopy_fl
	movsd	L_SR(%rbp), %xmm0
	comisd	%xmm1, %xmm0
	jb	.Lcopy_fr
	jmp	.Lhll_flux

.Lhllc_start:
	movsd	L_SL(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	jae	.Lcopy_fl
	movsd	L_SR(%rbp), %xmm0
	comisd	%xmm1, %xmm0
	jb	.Lcopy_fr

	/* HLLC contact speed and pressure. */
	movsd	L_RHOL(%rbp), %xmm0
	movsd	L_SL(%rbp), %xmm1
	subsd	L_UL(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, L_ML(%rbp)

	movsd	L_RHOR(%rbp), %xmm0
	movsd	L_SR(%rbp), %xmm1
	subsd	L_UR(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, L_MR(%rbp)

	movsd	L_MR(%rbp), %xmm2
	mulsd	L_UR(%rbp), %xmm2
	movsd	L_ML(%rbp), %xmm3
	mulsd	L_UL(%rbp), %xmm3
	subsd	%xmm3, %xmm2
	addsd	32(%r9), %xmm2
	subsd	32(%r10), %xmm2
	movsd	L_MR(%rbp), %xmm4
	subsd	L_ML(%rbp), %xmm4
	divsd	%xmm4, %xmm2
	movsd	%xmm2, L_QS(%rbp)

	movsd	L_ML(%rbp), %xmm0
	movapd	%xmm2, %xmm1
	subsd	L_UL(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	addsd	32(%r9), %xmm0
	movsd	%xmm0, L_PS(%rbp)

	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm2
	jae	.Lstar_left

	movsd	L_SR(%rbp), %xmm0
	movsd	%xmm0, L_S(%rbp)
	movq	%r10, %r11
	leaq	L_UCR(%rbp), %rax
	leaq	L_FR(%rbp), %r8
	jmp	.Lmake_star

.Lstar_left:
	movsd	L_SL(%rbp), %xmm0
	movsd	%xmm0, L_S(%rbp)
	movq	%r9, %r11
	leaq	L_UCL(%rbp), %rax
	leaq	L_FL(%rbp), %r8

.Lmake_star:
	movsd	L_S(%rbp), %xmm0
	subsd	8(%r11), %xmm0
	movsd	%xmm0, L_K(%rbp)
	movsd	L_S(%rbp), %xmm1
	subsd	L_QS(%rbp), %xmm1
	movsd	%xmm1, L_D(%rbp)

	movsd	0(%r11), %xmm2
	mulsd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2
	movsd	%xmm2, L_STAR(%rbp)

	movapd	%xmm2, %xmm3
	mulsd	L_QS(%rbp), %xmm3
	movsd	%xmm3, L_STAR+8(%rbp)

	movapd	%xmm2, %xmm3
	mulsd	16(%r11), %xmm3
	movsd	%xmm3, L_STAR+16(%rbp)

	movapd	%xmm2, %xmm3
	mulsd	24(%r11), %xmm3
	movsd	%xmm3, L_STAR+24(%rbp)

	movsd	32(%rax), %xmm5
	mulsd	L_K(%rbp), %xmm5
	movsd	L_PS(%rbp), %xmm6
	mulsd	L_QS(%rbp), %xmm6
	addsd	%xmm6, %xmm5
	movsd	32(%r11), %xmm6
	mulsd	8(%r11), %xmm6
	subsd	%xmm6, %xmm5
	divsd	L_D(%rbp), %xmm5
	movsd	%xmm5, L_STAR+32(%rbp)

	xorl	%r11d, %r11d
.Lstar_flux_loop:
	movsd	0(%r8,%r11), %xmm0
	movsd	L_STAR(%rbp,%r11), %xmm1
	subsd	0(%rax,%r11), %xmm1
	mulsd	L_S(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, 0(%rdi,%r11)
	addq	$8, %r11
	cmpq	$40, %r11
	jne	.Lstar_flux_loop
	jmp	.Lviscosity

.Lhll_flux:
	xorl	%r8d, %r8d
.Lhll_loop:
	movsd	L_SR(%rbp), %xmm0
	mulsd	L_FL(%rbp,%r8), %xmm0
	movsd	L_SL(%rbp), %xmm1
	mulsd	L_FR(%rbp,%r8), %xmm1
	subsd	%xmm1, %xmm0
	movsd	L_SR(%rbp), %xmm2
	mulsd	L_SL(%rbp), %xmm2
	movsd	L_UCR(%rbp,%r8), %xmm3
	subsd	L_UCL(%rbp,%r8), %xmm3
	mulsd	%xmm2, %xmm3
	addsd	%xmm3, %xmm0
	movsd	L_SR(%rbp), %xmm4
	subsd	L_SL(%rbp), %xmm4
	divsd	%xmm4, %xmm0
	movsd	%xmm0, 0(%rdi,%r8)
	addq	$8, %r8
	cmpq	$40, %r8
	jne	.Lhll_loop
	jmp	.Lviscosity

.Lcopy_fl:
	leaq	L_FL(%rbp), %rax
	jmp	.Lcopy_selected
.Lcopy_fr:
	leaq	L_FR(%rbp), %rax
.Lcopy_selected:
	xorl	%r8d, %r8d
.Lcopy_loop:
	movsd	0(%rax,%r8), %xmm0
	movsd	%xmm0, 0(%rdi,%r8)
	addq	$8, %r8
	cmpq	$40, %r8
	jne	.Lcopy_loop
	jmp	.Lviscosity

.Lzero_flux:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, 0(%rdi)
	movsd	%xmm0, 8(%rdi)
	movsd	%xmm0, 16(%rdi)
	movsd	%xmm0, 24(%rdi)
	movsd	%xmm0, 32(%rdi)

.Lviscosity:
	movsd	L_CVISC(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	je	.Lface_done

	movsd	8(%rsi), %xmm0
	subsd	64(%rsi), %xmm0
	maxsd	%xmm1, %xmm0
	mulsd	L_CVISC(%rbp), %xmm0
	movsd	%xmm0, L_NU(%rbp)

	/* Conserved vector of cell A. */
	movsd	0(%rsi), %xmm0
	movsd	%xmm0, L_VUA(%rbp)
	movsd	8(%rsi), %xmm1
	movapd	%xmm0, %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, L_VUA+8(%rbp)
	movsd	16(%rsi), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, L_VUA+16(%rbp)
	movsd	24(%rsi), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, L_VUA+24(%rbp)

	movapd	%xmm1, %xmm2
	mulsd	%xmm1, %xmm2
	movsd	16(%rsi), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	movsd	24(%rsi), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	mulsd	%xmm0, %xmm2
	mulsd	.L_c_half(%rip), %xmm2
	addsd	48(%rsi), %xmm2
	movsd	%xmm2, L_VUA+32(%rbp)

	/* Conserved vector of cell B. */
	leaq	56(%rsi), %r11
	movsd	0(%r11), %xmm0
	movsd	%xmm0, L_VUB(%rbp)
	movsd	8(%r11), %xmm1
	movapd	%xmm0, %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, L_VUB+8(%rbp)
	movsd	16(%r11), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, L_VUB+16(%rbp)
	movsd	24(%r11), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, L_VUB+24(%rbp)

	movapd	%xmm1, %xmm2
	mulsd	%xmm1, %xmm2
	movsd	16(%r11), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	movsd	24(%r11), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	mulsd	%xmm0, %xmm2
	mulsd	.L_c_half(%rip), %xmm2
	addsd	48(%r11), %xmm2
	movsd	%xmm2, L_VUB+32(%rbp)

	xorl	%r8d, %r8d
.Lvisc_loop:
	movsd	0(%rdi,%r8), %xmm1
	movsd	L_VUA(%rbp,%r8), %xmm0
	subsd	L_VUB(%rbp,%r8), %xmm0
	mulsd	L_NU(%rbp), %xmm0
	addsd	%xmm0, %xmm1
	movsd	%xmm1, 0(%rdi,%r8)
	addq	$8, %r8
	cmpq	$40, %r8
	jne	.Lvisc_loop

.Lface_done:
	addq	$56, %rsi
	addq	$112, %r9
	addq	$40, %rdi
	addq	$8, %rdx
	decq	%rcx
	jne	.Lface_loop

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
.L_abs_mask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.p2align	3
.L_c_one:
	.double	1.0
.L_c_den_min:
	.double	1e-99
.L_c_eps:
	.double	1e-36
.L_c_085:
	.double	0.85
.L_c_010:
	.double	0.10
.L_c_075:
	.double	0.75
.L_c_050:
	.double	0.50
.L_c_13_12:
	.double	1.083333333333333333333333333333
.L_c_quarter:
	.double	0.25
.L_c_d01:
	.double	0.1
.L_c_d06:
	.double	0.6
.L_c_d03:
	.double	0.3
.L_c_three:
	.double	3.0
.L_c_seven:
	.double	7.0
.L_c_eleven:
	.double	11.0
.L_c_five:
	.double	5.0
.L_c_inv6:
	.double	0.166666666666666666666666666667
.L_c_half:
	.double	0.5

	.section	.note.GNU-stack,"",@progbits
