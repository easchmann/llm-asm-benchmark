	.text
	.globl spark_riemann
	.type spark_riemann, @function

	.macro SIDE p, uo, fo, ueo, peo
	movsd	(\p), %xmm0
	movsd	8(\p), %xmm1
	movsd	16(\p), %xmm2
	movsd	24(\p), %xmm3
	movsd	32(\p), %xmm4
	movsd	40(\p), %xmm5
	movsd	48(\p), %xmm6
	movsd	%xmm1, \ueo(%rsp)
	movsd	%xmm4, \peo(%rsp)
	mulsd	%xmm4, %xmm5
	divsd	%xmm0, %xmm5
	sqrtsd	%xmm5, %xmm5
	movapd	%xmm1, %xmm7
	mulsd	%xmm1, %xmm7
	movapd	%xmm2, %xmm8
	mulsd	%xmm2, %xmm8
	addsd	%xmm8, %xmm7
	movapd	%xmm3, %xmm8
	mulsd	%xmm3, %xmm8
	addsd	%xmm8, %xmm7
	mulsd	%xmm0, %xmm7
	mulsd	.Lhalf(%rip), %xmm7
	addsd	%xmm6, %xmm7
	movapd	%xmm0, %xmm8
	mulsd	%xmm1, %xmm8
	movapd	%xmm0, %xmm9
	mulsd	%xmm2, %xmm9
	movapd	%xmm0, %xmm10
	mulsd	%xmm3, %xmm10
	movsd	%xmm0, \uo(%rsp)
	movsd	%xmm8, \uo+8(%rsp)
	movsd	%xmm9, \uo+16(%rsp)
	movsd	%xmm10, \uo+24(%rsp)
	movsd	%xmm7, \uo+32(%rsp)
	movsd	%xmm8, \fo(%rsp)
	movapd	%xmm8, %xmm6
	mulsd	%xmm1, %xmm6
	addsd	%xmm4, %xmm6
	movsd	%xmm6, \fo+8(%rsp)
	movapd	%xmm8, %xmm9
	mulsd	%xmm2, %xmm9
	movsd	%xmm9, \fo+16(%rsp)
	mulsd	%xmm3, %xmm8
	movsd	%xmm8, \fo+24(%rsp)
	addsd	%xmm4, %xmm7
	mulsd	%xmm1, %xmm7
	movsd	%xmm7, \fo+32(%rsp)
	movapd	%xmm1, %xmm11
	subsd	%xmm5, %xmm11
	movapd	%xmm1, %xmm12
	addsd	%xmm5, %xmm12
	.endm

	.macro COPY off
	movups	\off(%rsp), %xmm0
	movups	%xmm0, (%r9)
	movups	\off+16(%rsp), %xmm0
	movups	%xmm0, 16(%r9)
	movsd	\off+32(%rsp), %xmm0
	movsd	%xmm0, 32(%r9)
	.endm

	.macro HLLEK k
	movsd	40+8*\k(%rsp), %xmm3
	mulsd	%xmm14, %xmm3
	movsd	120+8*\k(%rsp), %xmm4
	mulsd	%xmm13, %xmm4
	subsd	%xmm4, %xmm3
	movsd	80+8*\k(%rsp), %xmm5
	subsd	0+8*\k(%rsp), %xmm5
	mulsd	%xmm1, %xmm5
	addsd	%xmm5, %xmm3
	divsd	%xmm2, %xmm3
	movsd	%xmm3, 8*\k(%r9)
	.endm

	.macro OUTK uo, fo, k
	movsd	\uo+8*\k(%rsp), %xmm0
	subsd	%xmm0, %xmm2
	mulsd	%xmm7, %xmm2
	addsd	\fo+8*\k(%rsp), %xmm2
	movsd	%xmm2, 8*\k(%r9)
	.endm

	# qs in xmm5, ps in xmm6
	.macro STAR uo, fo, ueo, peo, S
	movapd	\S, %xmm7
	movsd	\ueo(%rsp), %xmm8
	movsd	\peo(%rsp), %xmm12
	movapd	%xmm7, %xmm9
	subsd	%xmm5, %xmm9		# S-qs
	subsd	%xmm8, %xmm7		# S-u
	movapd	%xmm7, %xmm10
	divsd	%xmm9, %xmm10		# r
	movapd	%xmm6, %xmm11
	mulsd	%xmm5, %xmm11
	mulsd	%xmm8, %xmm12
	subsd	%xmm12, %xmm11
	divsd	%xmm9, %xmm11		# term
	movapd	\S, %xmm7
	# k=0
	movsd	\uo(%rsp), %xmm2
	mulsd	%xmm10, %xmm2
	OUTK	\uo, \fo, 0
	# k=1
	movsd	\uo(%rsp), %xmm2
	mulsd	%xmm10, %xmm2
	mulsd	%xmm5, %xmm2
	OUTK	\uo, \fo, 1
	# k=2
	movsd	\uo+16(%rsp), %xmm2
	mulsd	%xmm10, %xmm2
	OUTK	\uo, \fo, 2
	# k=3
	movsd	\uo+24(%rsp), %xmm2
	mulsd	%xmm10, %xmm2
	OUTK	\uo, \fo, 3
	# k=4
	movsd	\uo+32(%rsp), %xmm2
	mulsd	%xmm10, %xmm2
	addsd	%xmm11, %xmm2
	OUTK	\uo, \fo, 4
	.endm

spark_riemann:
	subq	$216, %rsp
	movapd	%xmm0, %xmm15		# tiny
	movq	%rdx, %rax		# left state ptr: qp + 56*f
	leaq	56(%rsi), %r10		# right state ptr: qm + 56*(f+1)
	incq	%rdi			# face count n+1
.Lloop:
	movsd	(%rax), %xmm0
	ucomisd	%xmm0, %xmm15
	ja	.Lzero
	movsd	32(%rax), %xmm0
	ucomisd	%xmm0, %xmm15
	ja	.Lzero
	movsd	(%r10), %xmm0
	ucomisd	%xmm0, %xmm15
	ja	.Lzero
	movsd	32(%r10), %xmm0
	ucomisd	%xmm0, %xmm15
	ja	.Lzero

	SIDE	%rax, 0, 40, 176, 184
	movapd	%xmm11, %xmm13
	movapd	%xmm12, %xmm14
	SIDE	%r10, 80, 120, 192, 200
	minsd	%xmm11, %xmm13		# SL
	maxsd	%xmm12, %xmm14		# SR

	xorpd	%xmm0, %xmm0
	testq	%r8, %r8
	jz	.Lhllc
	cmpq	$0, (%rcx)
	jne	.Lhlle
	cmpq	$0, 8(%rcx)
	jne	.Lhlle
	jmp	.Lhllc

.Lhlle:
	ucomisd	%xmm0, %xmm13
	ja	.LcopyL
	ucomisd	%xmm14, %xmm0
	ja	.LcopyR
	movapd	%xmm14, %xmm1
	mulsd	%xmm13, %xmm1		# SR*SL
	movapd	%xmm14, %xmm2
	subsd	%xmm13, %xmm2		# SR-SL
	HLLEK	0
	HLLEK	1
	HLLEK	2
	HLLEK	3
	HLLEK	4
	jmp	.Lnext

.Lhllc:
	ucomisd	%xmm0, %xmm13
	jae	.LcopyL
	movsd	176(%rsp), %xmm8	# uL
	movsd	184(%rsp), %xmm9	# pL
	movsd	192(%rsp), %xmm10	# uR
	movsd	200(%rsp), %xmm11	# pR
	movapd	%xmm13, %xmm1
	subsd	%xmm8, %xmm1		# SL-uL
	movapd	%xmm14, %xmm2
	subsd	%xmm10, %xmm2		# SR-uR
	movsd	0(%rsp), %xmm3
	mulsd	%xmm1, %xmm3		# rhoL*(SL-uL)
	movsd	80(%rsp), %xmm4
	mulsd	%xmm2, %xmm4		# rhoR*(SR-uR)
	movapd	%xmm4, %xmm5
	mulsd	%xmm10, %xmm5
	movapd	%xmm3, %xmm6
	mulsd	%xmm8, %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm9, %xmm5
	subsd	%xmm11, %xmm5
	subsd	%xmm3, %xmm4
	divsd	%xmm4, %xmm5		# qs
	movapd	%xmm5, %xmm6
	subsd	%xmm8, %xmm6
	mulsd	%xmm3, %xmm6
	addsd	%xmm9, %xmm6		# ps
	ucomisd	%xmm0, %xmm5
	jae	.LstarL
	ucomisd	%xmm14, %xmm0
	ja	.LcopyR
	STAR	80, 120, 192, 200, %xmm14
	jmp	.Lnext
.LstarL:
	STAR	0, 40, 176, 184, %xmm13
	jmp	.Lnext

.LcopyL:
	COPY	40
	jmp	.Lnext
.LcopyR:
	COPY	120
	jmp	.Lnext
.Lzero:
	xorpd	%xmm0, %xmm0
	movups	%xmm0, (%r9)
	movups	%xmm0, 16(%r9)
	movsd	%xmm0, 32(%r9)
.Lnext:
	addq	$40, %r9
	addq	$56, %rax
	addq	$56, %r10
	addq	$8, %rcx
	decq	%rdi
	jnz	.Lloop
	addq	$216, %rsp
	ret

	.size spark_riemann, .-spark_riemann

	.section .rodata
	.align 8
.Lhalf:
	.double 0.5
	.section .note.GNU-stack,"",@progbits
