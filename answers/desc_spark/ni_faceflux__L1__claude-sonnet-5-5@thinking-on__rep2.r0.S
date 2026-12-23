	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function

# Stack frame (offsets from %rsp):
#   0 tiny, 8 smalldens, 16 smallpres, 24 cvisc
#   32 BL (left state of the current cell), 88 BR (right state of the current cell)
#   144 PR (right state of the previous cell)
#   200 FO (output flux), 240 UL, 280 UR, 320 FL, 360 FR
#   400 SL, 408 SR, 416 CA, 456 CB

.macro STATEFLUX ST, UU, FF
	movsd	\ST(%rsp), %xmm0
	movsd	\ST+8(%rsp), %xmm1
	movsd	\ST+16(%rsp), %xmm2
	movsd	\ST+24(%rsp), %xmm3
	movsd	\ST+32(%rsp), %xmm4
	movsd	%xmm0, \UU(%rsp)
	movapd	%xmm0, %xmm5
	mulsd	%xmm1, %xmm5
	movsd	%xmm5, \UU+8(%rsp)
	movapd	%xmm0, %xmm5
	mulsd	%xmm2, %xmm5
	movsd	%xmm5, \UU+16(%rsp)
	movapd	%xmm0, %xmm5
	mulsd	%xmm3, %xmm5
	movsd	%xmm5, \UU+24(%rsp)
	movapd	%xmm1, %xmm6
	mulsd	%xmm1, %xmm6
	movapd	%xmm2, %xmm7
	mulsd	%xmm2, %xmm7
	addsd	%xmm7, %xmm6
	movapd	%xmm3, %xmm7
	mulsd	%xmm3, %xmm7
	addsd	%xmm7, %xmm6
	movapd	%xmm0, %xmm8
	mulsd	kC05(%rip), %xmm0
	mulsd	%xmm6, %xmm0
	addsd	\ST+48(%rsp), %xmm0
	movsd	%xmm0, \UU+32(%rsp)
	movapd	%xmm8, %xmm5
	mulsd	%xmm1, %xmm5
	movsd	%xmm5, \FF(%rsp)
	movsd	\UU+8(%rsp), %xmm5
	mulsd	%xmm1, %xmm5
	addsd	%xmm4, %xmm5
	movsd	%xmm5, \FF+8(%rsp)
	movsd	\UU+16(%rsp), %xmm5
	mulsd	%xmm1, %xmm5
	movsd	%xmm5, \FF+16(%rsp)
	movsd	\UU+24(%rsp), %xmm5
	mulsd	%xmm1, %xmm5
	movsd	%xmm5, \FF+24(%rsp)
	addsd	%xmm4, %xmm0
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, \FF+32(%rsp)
.endm

.macro COPYFO SRC
	movsd	\SRC(%rsp), %xmm0
	movsd	%xmm0, 200(%rsp)
	movsd	\SRC+8(%rsp), %xmm0
	movsd	%xmm0, 208(%rsp)
	movsd	\SRC+16(%rsp), %xmm0
	movsd	%xmm0, 216(%rsp)
	movsd	\SRC+24(%rsp), %xmm0
	movsd	%xmm0, 224(%rsp)
	movsd	\SRC+32(%rsp), %xmm0
	movsd	%xmm0, 232(%rsp)
.endm

.macro HLL1 o
	movsd	320+\o(%rsp), %xmm0
	mulsd	%xmm10, %xmm0
	movsd	360+\o(%rsp), %xmm1
	mulsd	%xmm11, %xmm1
	subsd	%xmm1, %xmm0
	movsd	280+\o(%rsp), %xmm1
	subsd	240+\o(%rsp), %xmm1
	mulsd	%xmm13, %xmm1
	addsd	%xmm1, %xmm0
	divsd	%xmm12, %xmm0
	movsd	%xmm0, 200+\o(%rsp)
.endm

.macro HLLCF o, REG, KU, KF
	movapd	\REG, %xmm0
	subsd	\KU, %xmm0
	mulsd	%xmm10, %xmm0
	addsd	\KF, %xmm0
	movsd	%xmm0, 200+\o(%rsp)
.endm

.macro CONS off, slot
	movsd	\off(%r14), %xmm4
	movsd	\off+8(%r14), %xmm5
	movsd	\off+16(%r14), %xmm6
	movsd	\off+24(%r14), %xmm7
	movsd	%xmm4, \slot(%rsp)
	movapd	%xmm4, %xmm8
	mulsd	%xmm5, %xmm8
	movsd	%xmm8, \slot+8(%rsp)
	movapd	%xmm4, %xmm8
	mulsd	%xmm6, %xmm8
	movsd	%xmm8, \slot+16(%rsp)
	movapd	%xmm4, %xmm8
	mulsd	%xmm7, %xmm8
	movsd	%xmm8, \slot+24(%rsp)
	mulsd	%xmm5, %xmm5
	mulsd	%xmm6, %xmm6
	mulsd	%xmm7, %xmm7
	addsd	%xmm6, %xmm5
	addsd	%xmm7, %xmm5
	mulsd	kC05(%rip), %xmm4
	mulsd	%xmm5, %xmm4
	addsd	\off+48(%r14), %xmm4
	movsd	%xmm4, \slot+32(%rsp)
.endm

.macro VADD o
	movsd	416+\o(%rsp), %xmm1
	subsd	456+\o(%rsp), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	200+\o(%rsp), %xmm1
	movsd	%xmm1, \o(%r8)
.endm

ni_faceflux:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$512, %rsp
	movsd	%xmm0, (%rsp)
	movsd	%xmm1, 8(%rsp)
	movsd	%xmm2, 16(%rsp)
	movsd	%xmm3, 24(%rsp)
	movq	%rdi, %r13
	movq	%rsi, %r14
	movq	%rcx, %r15
	movq	$-1, %r12

.Lcell:
	# ---- flattening coefficient ----
	movsd	200(%r14), %xmm0
	subsd	88(%r14), %xmm0
	andpd	kABS(%rip), %xmm0
	movsd	256(%r14), %xmm1
	subsd	32(%r14), %xmm1
	andpd	kABS(%rip), %xmm1
	maxsd	kC1e99(%rip), %xmm1
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2
	movsd	kC085(%rip), %xmm3
	subsd	%xmm2, %xmm3
	divsd	kC010(%rip), %xmm3
	minsd	kC1(%rip), %xmm3
	maxsd	kC0(%rip), %xmm3
	movsd	152(%r14), %xmm4
	mulsd	144(%r14), %xmm4
	divsd	%xmm4, %xmm0
	movsd	kC075(%rip), %xmm5
	subsd	%xmm0, %xmm5
	divsd	kC050(%rip), %xmm5
	minsd	kC1(%rip), %xmm5
	maxsd	%xmm3, %xmm5
	movsd	120(%r14), %xmm6
	movsd	176(%r14), %xmm7
	cmpltsd	%xmm6, %xmm7
	andpd	%xmm7, %xmm5
	movsd	kC1(%rip), %xmm8
	andnpd	%xmm8, %xmm7
	orpd	%xmm7, %xmm5
	minsd	kC1(%rip), %xmm5
	movapd	%xmm5, %xmm15
	movsd	kC1(%rip), %xmm14
	subsd	%xmm15, %xmm14

	# ---- reconstruction, variable loop ----
	xorl	%ebx, %ebx
.Lkloop:
	movsd	(%r14,%rbx), %xmm0
	movsd	56(%r14,%rbx), %xmm1
	movsd	112(%r14,%rbx), %xmm2
	movsd	168(%r14,%rbx), %xmm3
	movsd	224(%r14,%rbx), %xmm4
	# b1 -> xmm6
	movapd	%xmm1, %xmm5
	mulsd	kC2(%rip), %xmm5
	movapd	%xmm0, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm2, %xmm6
	mulsd	%xmm6, %xmm6
	mulsd	kC1312(%rip), %xmm6
	movapd	%xmm1, %xmm7
	mulsd	kC4(%rip), %xmm7
	movapd	%xmm2, %xmm8
	mulsd	kC3(%rip), %xmm8
	movapd	%xmm0, %xmm9
	subsd	%xmm7, %xmm9
	addsd	%xmm8, %xmm9
	mulsd	%xmm9, %xmm9
	mulsd	kC025(%rip), %xmm9
	addsd	%xmm9, %xmm6
	# b2 -> xmm7
	movapd	%xmm2, %xmm5
	mulsd	kC2(%rip), %xmm5
	movapd	%xmm1, %xmm7
	subsd	%xmm5, %xmm7
	addsd	%xmm3, %xmm7
	mulsd	%xmm7, %xmm7
	mulsd	kC1312(%rip), %xmm7
	movapd	%xmm1, %xmm9
	subsd	%xmm3, %xmm9
	mulsd	%xmm9, %xmm9
	mulsd	kC025(%rip), %xmm9
	addsd	%xmm9, %xmm7
	# b3 -> xmm8
	movapd	%xmm3, %xmm5
	mulsd	kC2(%rip), %xmm5
	movapd	%xmm2, %xmm8
	subsd	%xmm5, %xmm8
	addsd	%xmm4, %xmm8
	mulsd	%xmm8, %xmm8
	mulsd	kC1312(%rip), %xmm8
	movapd	%xmm2, %xmm9
	mulsd	kC3(%rip), %xmm9
	movapd	%xmm3, %xmm5
	mulsd	kC4(%rip), %xmm5
	subsd	%xmm5, %xmm9
	addsd	%xmm4, %xmm9
	mulsd	%xmm9, %xmm9
	mulsd	kC025(%rip), %xmm9
	addsd	%xmm9, %xmm8
	# tau
	movapd	%xmm6, %xmm9
	subsd	%xmm8, %xmm9
	andpd	kABS(%rip), %xmm9
	movsd	kE36(%rip), %xmm10
	movapd	%xmm6, %xmm11
	addsd	%xmm10, %xmm11
	movapd	%xmm9, %xmm5
	divsd	%xmm11, %xmm5
	addsd	kC1(%rip), %xmm5
	movapd	%xmm5, %xmm11
	movapd	%xmm7, %xmm12
	addsd	%xmm10, %xmm12
	movapd	%xmm9, %xmm5
	divsd	%xmm12, %xmm5
	addsd	kC1(%rip), %xmm5
	movapd	%xmm5, %xmm12
	movapd	%xmm8, %xmm13
	addsd	%xmm10, %xmm13
	movapd	%xmm9, %xmm5
	divsd	%xmm13, %xmm5
	addsd	kC1(%rip), %xmm5
	movapd	%xmm5, %xmm13
	# right weights -> xmm5..7
	movapd	%xmm11, %xmm5
	mulsd	kW01(%rip), %xmm5
	movapd	%xmm12, %xmm6
	mulsd	kW06(%rip), %xmm6
	movapd	%xmm13, %xmm7
	mulsd	kW03(%rip), %xmm7
	movapd	%xmm5, %xmm8
	addsd	%xmm6, %xmm8
	addsd	%xmm7, %xmm8
	divsd	%xmm8, %xmm5
	divsd	%xmm8, %xmm6
	divsd	%xmm8, %xmm7
	# left weights -> xmm11..13
	mulsd	kW03(%rip), %xmm11
	mulsd	kW06(%rip), %xmm12
	mulsd	kW01(%rip), %xmm13
	movapd	%xmm11, %xmm8
	addsd	%xmm12, %xmm8
	addsd	%xmm13, %xmm8
	divsd	%xmm8, %xmm11
	divsd	%xmm8, %xmm12
	divsd	%xmm8, %xmm13
	# r -> xmm10
	movapd	%xmm0, %xmm8
	mulsd	kC2(%rip), %xmm8
	movapd	%xmm1, %xmm9
	mulsd	kC7(%rip), %xmm9
	subsd	%xmm9, %xmm8
	movapd	%xmm2, %xmm9
	mulsd	kC11(%rip), %xmm9
	addsd	%xmm9, %xmm8
	divsd	kC6(%rip), %xmm8
	mulsd	%xmm5, %xmm8
	movapd	%xmm8, %xmm10
	movapd	%xmm2, %xmm8
	mulsd	kC5(%rip), %xmm8
	subsd	%xmm1, %xmm8
	movapd	%xmm3, %xmm9
	mulsd	kC2(%rip), %xmm9
	addsd	%xmm9, %xmm8
	divsd	kC6(%rip), %xmm8
	mulsd	%xmm6, %xmm8
	addsd	%xmm8, %xmm10
	movapd	%xmm2, %xmm8
	mulsd	kC2(%rip), %xmm8
	movapd	%xmm3, %xmm9
	mulsd	kC5(%rip), %xmm9
	addsd	%xmm9, %xmm8
	subsd	%xmm4, %xmm8
	divsd	kC6(%rip), %xmm8
	mulsd	%xmm7, %xmm8
	addsd	%xmm8, %xmm10
	# l -> xmm5
	movapd	%xmm1, %xmm5
	mulsd	kC5(%rip), %xmm5
	subsd	%xmm0, %xmm5
	movapd	%xmm2, %xmm9
	mulsd	kC2(%rip), %xmm9
	addsd	%xmm9, %xmm5
	divsd	kC6(%rip), %xmm5
	mulsd	%xmm11, %xmm5
	movapd	%xmm1, %xmm8
	mulsd	kC2(%rip), %xmm8
	movapd	%xmm2, %xmm9
	mulsd	kC5(%rip), %xmm9
	addsd	%xmm9, %xmm8
	subsd	%xmm3, %xmm8
	divsd	kC6(%rip), %xmm8
	mulsd	%xmm12, %xmm8
	addsd	%xmm8, %xmm5
	movapd	%xmm2, %xmm8
	mulsd	kC11(%rip), %xmm8
	movapd	%xmm3, %xmm9
	mulsd	kC7(%rip), %xmm9
	subsd	%xmm9, %xmm8
	movapd	%xmm4, %xmm9
	mulsd	kC2(%rip), %xmm9
	addsd	%xmm9, %xmm8
	divsd	kC6(%rip), %xmm8
	mulsd	%xmm13, %xmm8
	addsd	%xmm8, %xmm5
	# flatten blend
	mulsd	%xmm15, %xmm5
	movapd	%xmm14, %xmm8
	mulsd	%xmm2, %xmm8
	addsd	%xmm8, %xmm5
	mulsd	%xmm15, %xmm10
	movapd	%xmm14, %xmm8
	mulsd	%xmm2, %xmm8
	addsd	%xmm8, %xmm10
	# monotonicity check
	movapd	%xmm10, %xmm8
	subsd	%xmm2, %xmm8
	movapd	%xmm2, %xmm9
	subsd	%xmm5, %xmm9
	mulsd	%xmm9, %xmm8
	xorpd	%xmm9, %xmm9
	cmplesd	%xmm9, %xmm8
	movapd	%xmm8, %xmm6
	movapd	%xmm8, %xmm9
	andpd	%xmm2, %xmm9
	andnpd	%xmm5, %xmm8
	orpd	%xmm9, %xmm8
	movapd	%xmm6, %xmm9
	andpd	%xmm2, %xmm9
	andnpd	%xmm10, %xmm6
	orpd	%xmm9, %xmm6
	movsd	%xmm8, 32(%rsp,%rbx)
	movsd	%xmm6, 88(%rsp,%rbx)
	addq	$8, %rbx
	cmpq	$56, %rbx
	jne	.Lkloop

	# ---- clamps ----
	movsd	8(%rsp), %xmm0
	movsd	16(%rsp), %xmm1
	movsd	32(%rsp), %xmm2
	maxsd	%xmm0, %xmm2
	movsd	%xmm2, 32(%rsp)
	movsd	64(%rsp), %xmm2
	maxsd	%xmm1, %xmm2
	movsd	%xmm2, 64(%rsp)
	movsd	88(%rsp), %xmm2
	maxsd	%xmm0, %xmm2
	movsd	%xmm2, 88(%rsp)
	movsd	120(%rsp), %xmm2
	maxsd	%xmm1, %xmm2
	movsd	%xmm2, 120(%rsp)

	testq	%r12, %r12
	js	.Lskipface

	# ---- face r12: L = PR (144), R = BL (32) ----
	movsd	144(%rsp), %xmm0
	minsd	32(%rsp), %xmm0
	minsd	176(%rsp), %xmm0
	minsd	64(%rsp), %xmm0
	movsd	(%rsp), %xmm1
	ucomisd	%xmm1, %xmm0
	jb	.Lzero

	STATEFLUX 144, 240, 320
	STATEFLUX 32, 280, 360

	movsd	184(%rsp), %xmm0
	mulsd	176(%rsp), %xmm0
	divsd	144(%rsp), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	72(%rsp), %xmm1
	mulsd	64(%rsp), %xmm1
	divsd	32(%rsp), %xmm1
	sqrtsd	%xmm1, %xmm1
	movsd	152(%rsp), %xmm2
	movsd	40(%rsp), %xmm3
	movapd	%xmm2, %xmm4
	subsd	%xmm0, %xmm4
	movapd	%xmm3, %xmm5
	subsd	%xmm1, %xmm5
	minsd	%xmm5, %xmm4
	addsd	%xmm0, %xmm2
	addsd	%xmm1, %xmm3
	maxsd	%xmm3, %xmm2
	movsd	%xmm4, 400(%rsp)
	movsd	%xmm2, 408(%rsp)

	testq	%r15, %r15
	jz	.Lnohyb
	cmpq	$0, (%rdx,%r12,8)
	jne	.Lhll
	cmpq	$0, 8(%rdx,%r12,8)
	jne	.Lhll
.Lnohyb:
	movsd	400(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jae	.LcopyL
	movsd	408(%rsp), %xmm0
	ucomisd	%xmm1, %xmm0
	jb	.LcopyR
	# HLLC
	movsd	400(%rsp), %xmm8
	movsd	408(%rsp), %xmm9
	movapd	%xmm8, %xmm0
	subsd	152(%rsp), %xmm0
	mulsd	144(%rsp), %xmm0
	movapd	%xmm9, %xmm1
	subsd	40(%rsp), %xmm1
	mulsd	32(%rsp), %xmm1
	movapd	%xmm1, %xmm2
	mulsd	40(%rsp), %xmm2
	movapd	%xmm0, %xmm3
	mulsd	152(%rsp), %xmm3
	subsd	%xmm3, %xmm2
	addsd	176(%rsp), %xmm2
	subsd	64(%rsp), %xmm2
	movapd	%xmm1, %xmm3
	subsd	%xmm0, %xmm3
	divsd	%xmm3, %xmm2
	movapd	%xmm2, %xmm3
	subsd	152(%rsp), %xmm3
	mulsd	%xmm0, %xmm3
	addsd	176(%rsp), %xmm3
	xorpd	%xmm4, %xmm4
	ucomisd	%xmm4, %xmm2
	jb	.LKright
	leaq	144(%rsp), %rax
	leaq	240(%rsp), %r9
	leaq	320(%rsp), %r10
	movapd	%xmm8, %xmm15
	jmp	.LKdone
.LKright:
	leaq	32(%rsp), %rax
	leaq	280(%rsp), %r9
	leaq	360(%rsp), %r10
	movapd	%xmm9, %xmm15
.LKdone:
	movapd	%xmm15, %xmm4
	subsd	8(%rax), %xmm4
	movapd	%xmm15, %xmm5
	subsd	%xmm2, %xmm5
	movsd	(%rax), %xmm6
	mulsd	%xmm4, %xmm6
	divsd	%xmm5, %xmm6
	movapd	%xmm6, %xmm7
	mulsd	%xmm2, %xmm7
	movsd	16(%r9), %xmm11
	mulsd	%xmm4, %xmm11
	divsd	%xmm5, %xmm11
	movsd	24(%r9), %xmm12
	mulsd	%xmm4, %xmm12
	divsd	%xmm5, %xmm12
	movsd	32(%r9), %xmm13
	mulsd	%xmm4, %xmm13
	movapd	%xmm3, %xmm14
	mulsd	%xmm2, %xmm14
	addsd	%xmm14, %xmm13
	movsd	32(%rax), %xmm14
	mulsd	8(%rax), %xmm14
	subsd	%xmm14, %xmm13
	divsd	%xmm5, %xmm13
	movapd	%xmm15, %xmm10
	HLLCF 0, %xmm6, (%r9), (%r10)
	HLLCF 8, %xmm7, 8(%r9), 8(%r10)
	HLLCF 16, %xmm11, 16(%r9), 16(%r10)
	HLLCF 24, %xmm12, 24(%r9), 24(%r10)
	HLLCF 32, %xmm13, 32(%r9), 32(%r10)
	jmp	.Lvisc

.Lhll:
	movsd	400(%rsp), %xmm11
	movsd	408(%rsp), %xmm10
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm11
	ja	.LcopyL
	ucomisd	%xmm1, %xmm10
	jb	.LcopyR
	movapd	%xmm10, %xmm12
	subsd	%xmm11, %xmm12
	movapd	%xmm10, %xmm13
	mulsd	%xmm11, %xmm13
	HLL1 0
	HLL1 8
	HLL1 16
	HLL1 24
	HLL1 32
	jmp	.Lvisc

.LcopyL:
	COPYFO 320
	jmp	.Lvisc
.LcopyR:
	COPYFO 360
	jmp	.Lvisc

.Lzero:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, 200(%rsp)
	movsd	%xmm0, 208(%rsp)
	movsd	%xmm0, 216(%rsp)
	movsd	%xmm0, 224(%rsp)
	movsd	%xmm0, 232(%rsp)

.Lvisc:
	movsd	24(%rsp), %xmm3
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm3
	jne	.Ldovisc
	jnp	.Lplain
.Ldovisc:
	movsd	64(%r14), %xmm0
	subsd	120(%r14), %xmm0
	maxsd	%xmm1, %xmm0
	mulsd	%xmm3, %xmm0
	CONS 56, 416
	CONS 112, 456
	VADD 0
	VADD 8
	VADD 16
	VADD 24
	VADD 32
	jmp	.Lfdone
.Lplain:
	movsd	200(%rsp), %xmm0
	movsd	%xmm0, (%r8)
	movsd	208(%rsp), %xmm0
	movsd	%xmm0, 8(%r8)
	movsd	216(%rsp), %xmm0
	movsd	%xmm0, 16(%r8)
	movsd	224(%rsp), %xmm0
	movsd	%xmm0, 24(%r8)
	movsd	232(%rsp), %xmm0
	movsd	%xmm0, 32(%r8)
.Lfdone:
	addq	$40, %r8

.Lskipface:
	# PR <- BR
	movsd	88(%rsp), %xmm0
	movsd	%xmm0, 144(%rsp)
	movsd	96(%rsp), %xmm0
	movsd	%xmm0, 152(%rsp)
	movsd	104(%rsp), %xmm0
	movsd	%xmm0, 160(%rsp)
	movsd	112(%rsp), %xmm0
	movsd	%xmm0, 168(%rsp)
	movsd	120(%rsp), %xmm0
	movsd	%xmm0, 176(%rsp)
	movsd	128(%rsp), %xmm0
	movsd	%xmm0, 184(%rsp)
	movsd	136(%rsp), %xmm0
	movsd	%xmm0, 192(%rsp)
	addq	$56, %r14
	incq	%r12
	cmpq	%r13, %r12
	jle	.Lcell

	addq	$512, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	ni_faceflux, .-ni_faceflux

	.section .rodata
	.balign 16
kABS:	.quad 0x7fffffffffffffff, 0x7fffffffffffffff
	.balign 8
kC0:	.double 0.0
kC1:	.double 1.0
kC2:	.double 2.0
kC3:	.double 3.0
kC4:	.double 4.0
kC5:	.double 5.0
kC6:	.double 6.0
kC7:	.double 7.0
kC11:	.double 11.0
kC1312:	.double 1.0833333333333333
kC025:	.double 0.25
kC05:	.double 0.5
kC085:	.double 0.85
kC075:	.double 0.75
kC010:	.double 0.10
kC050:	.double 0.50
kC1e99:	.double 1e-99
kE36:	.double 1e-36
kW01:	.double 0.1
kW03:	.double 0.3
kW06:	.double 0.6

	.section .note.GNU-stack,"",@progbits
