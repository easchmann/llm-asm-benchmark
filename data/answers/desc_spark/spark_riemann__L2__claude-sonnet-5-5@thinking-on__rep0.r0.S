	.text
	.globl	spark_riemann
	.type	spark_riemann, @function

# side macro: compute c, U, F for one side
# \ptr = state pointer, \fo = F offset, \uo = U offset, \co = c slot
.macro SIDE ptr, fo, uo, co
	movsd	(\ptr), %xmm0
	movsd	8(\ptr), %xmm1
	movsd	16(\ptr), %xmm2
	movsd	24(\ptr), %xmm3
	movsd	32(\ptr), %xmm4
	movsd	40(\ptr), %xmm5
	movsd	48(\ptr), %xmm6
	movapd	%xmm5, %xmm7
	mulsd	%xmm4, %xmm7
	divsd	%xmm0, %xmm7
	sqrtsd	%xmm7, %xmm7
	movsd	%xmm7, \co(%rsp)
	movsd	%xmm0, \uo(%rsp)
	movapd	%xmm0, %xmm8
	mulsd	%xmm1, %xmm8
	movsd	%xmm8, \uo+8(%rsp)
	movapd	%xmm0, %xmm9
	mulsd	%xmm2, %xmm9
	movsd	%xmm9, \uo+16(%rsp)
	movapd	%xmm0, %xmm10
	mulsd	%xmm3, %xmm10
	movsd	%xmm10, \uo+24(%rsp)
	movapd	%xmm8, %xmm11
	mulsd	%xmm1, %xmm11
	movapd	%xmm9, %xmm12
	mulsd	%xmm2, %xmm12
	addsd	%xmm12, %xmm11
	movapd	%xmm10, %xmm12
	mulsd	%xmm3, %xmm12
	addsd	%xmm12, %xmm11
	mulsd	.Lhalf(%rip), %xmm11
	addsd	%xmm6, %xmm11
	movsd	%xmm11, \uo+32(%rsp)
	# F
	movsd	%xmm8, \fo(%rsp)
	movapd	%xmm8, %xmm12
	mulsd	%xmm1, %xmm12
	addsd	%xmm4, %xmm12
	movsd	%xmm12, \fo+8(%rsp)
	movapd	%xmm8, %xmm12
	mulsd	%xmm2, %xmm12
	movsd	%xmm12, \fo+16(%rsp)
	movapd	%xmm8, %xmm12
	mulsd	%xmm3, %xmm12
	movsd	%xmm12, \fo+24(%rsp)
	movapd	%xmm11, %xmm12
	addsd	%xmm4, %xmm12
	mulsd	%xmm1, %xmm12
	movsd	%xmm12, \fo+32(%rsp)
.endm

.macro COPY base
	.irp k, 0, 8, 16, 24, 32
	movsd	\base+\k(%rsp), %xmm0
	movsd	%xmm0, \k(%r9)
	.endr
.endm

.macro EMIT k, fo, uo, s
	subsd	\uo+\k(%rsp), %xmm5
	mulsd	\s, %xmm5
	addsd	\fo+\k(%rsp), %xmm5
	movsd	%xmm5, \k(%r9)
.endm

# star flux: \ptr state, \fo F off, \uo U off, \s S register
# requires xmm11 = q*, xmm10 = p*
.macro STAR ptr, fo, uo, s
	movsd	(\ptr), %xmm0
	movapd	\s, %xmm1
	subsd	8(\ptr), %xmm1
	mulsd	%xmm1, %xmm0
	movapd	\s, %xmm2
	subsd	%xmm11, %xmm2
	divsd	%xmm2, %xmm0
	movsd	\uo+32(%rsp), %xmm3
	mulsd	%xmm1, %xmm3
	movapd	%xmm10, %xmm4
	mulsd	%xmm11, %xmm4
	addsd	%xmm4, %xmm3
	movsd	32(\ptr), %xmm4
	mulsd	8(\ptr), %xmm4
	subsd	%xmm4, %xmm3
	divsd	%xmm2, %xmm3
	movapd	%xmm0, %xmm5
	EMIT	0, \fo, \uo, \s
	movapd	%xmm0, %xmm5
	mulsd	%xmm11, %xmm5
	EMIT	8, \fo, \uo, \s
	movapd	%xmm0, %xmm5
	mulsd	16(\ptr), %xmm5
	EMIT	16, \fo, \uo, \s
	movapd	%xmm0, %xmm5
	mulsd	24(\ptr), %xmm5
	EMIT	24, \fo, \uo, \s
	movapd	%xmm3, %xmm5
	EMIT	32, \fo, \uo, \s
.endm

spark_riemann:
	subq	$192, %rsp
	movapd	%xmm0, %xmm15
	incq	%rdi
	addq	$56, %rsi
.Lloop:
	movsd	(%rdx), %xmm0
	ucomisd	%xmm0, %xmm15
	ja	.Lzero
	movsd	32(%rdx), %xmm0
	ucomisd	%xmm0, %xmm15
	ja	.Lzero
	movsd	(%rsi), %xmm0
	ucomisd	%xmm0, %xmm15
	ja	.Lzero
	movsd	32(%rsi), %xmm0
	ucomisd	%xmm0, %xmm15
	ja	.Lzero

	SIDE	%rdx, 0, 40, 160
	SIDE	%rsi, 80, 120, 168

	movsd	8(%rdx), %xmm0
	movapd	%xmm0, %xmm2
	subsd	160(%rsp), %xmm2
	addsd	160(%rsp), %xmm0
	movsd	8(%rsi), %xmm1
	movapd	%xmm1, %xmm3
	subsd	168(%rsp), %xmm3
	addsd	168(%rsp), %xmm1
	minsd	%xmm3, %xmm2
	maxsd	%xmm1, %xmm0
	movapd	%xmm2, %xmm13
	movapd	%xmm0, %xmm14
	xorpd	%xmm12, %xmm12

	testq	%r8, %r8
	jz	.Lhllc
	movq	(%rcx), %rax
	orq	8(%rcx), %rax
	jz	.Lhllc

	# HLLE
	ucomisd	%xmm12, %xmm13
	ja	.LcopyFL
	ucomisd	%xmm14, %xmm12
	ja	.LcopyFR
	movapd	%xmm14, %xmm11
	subsd	%xmm13, %xmm11
	movapd	%xmm14, %xmm10
	mulsd	%xmm13, %xmm10
	.irp k, 0, 8, 16, 24, 32
	movsd	0+\k(%rsp), %xmm0
	mulsd	%xmm14, %xmm0
	movsd	80+\k(%rsp), %xmm1
	mulsd	%xmm13, %xmm1
	subsd	%xmm1, %xmm0
	movsd	120+\k(%rsp), %xmm1
	subsd	40+\k(%rsp), %xmm1
	mulsd	%xmm10, %xmm1
	addsd	%xmm1, %xmm0
	divsd	%xmm11, %xmm0
	movsd	%xmm0, \k(%r9)
	.endr
	jmp	.Lnext

.Lhllc:
	ucomisd	%xmm12, %xmm13
	jae	.LcopyFL
	movsd	(%rdx), %xmm0
	movapd	%xmm13, %xmm2
	subsd	8(%rdx), %xmm2
	mulsd	%xmm2, %xmm0
	movsd	(%rsi), %xmm1
	movapd	%xmm14, %xmm3
	subsd	8(%rsi), %xmm3
	mulsd	%xmm3, %xmm1
	movsd	8(%rsi), %xmm4
	mulsd	%xmm1, %xmm4
	movsd	8(%rdx), %xmm5
	mulsd	%xmm0, %xmm5
	subsd	%xmm5, %xmm4
	addsd	32(%rdx), %xmm4
	subsd	32(%rsi), %xmm4
	movapd	%xmm1, %xmm6
	subsd	%xmm0, %xmm6
	divsd	%xmm6, %xmm4
	movapd	%xmm4, %xmm11
	movapd	%xmm11, %xmm10
	subsd	8(%rdx), %xmm10
	mulsd	%xmm0, %xmm10
	addsd	32(%rdx), %xmm10
	ucomisd	%xmm12, %xmm11
	jae	.LstarL
	ucomisd	%xmm12, %xmm14
	jae	.LstarR
	jmp	.LcopyFR

.LstarL:
	STAR	%rdx, 0, 40, %xmm13
	jmp	.Lnext
.LstarR:
	STAR	%rsi, 80, 120, %xmm14
	jmp	.Lnext
.LcopyFL:
	COPY	0
	jmp	.Lnext
.LcopyFR:
	COPY	80
	jmp	.Lnext
.Lzero:
	xorpd	%xmm0, %xmm0
	.irp k, 0, 8, 16, 24, 32
	movsd	%xmm0, \k(%r9)
	.endr
.Lnext:
	addq	$56, %rdx
	addq	$56, %rsi
	addq	$8, %rcx
	addq	$40, %r9
	decq	%rdi
	jnz	.Lloop
	addq	$192, %rsp
	ret
	.size	spark_riemann, .-spark_riemann

	.section .rodata
	.align 8
.Lhalf:
	.double 0.5
	.section .note.GNU-stack,"",@progbits
