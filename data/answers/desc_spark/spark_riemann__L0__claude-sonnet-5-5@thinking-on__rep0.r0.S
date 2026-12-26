	.text
	.globl spark_riemann
	.type spark_riemann, @function

# CHK x: accumulate mask of (x < tiny && x > 0) into xmm10
.macro CHK x
	movapd	\x, %xmm7
	cmpltsd	%xmm0, %xmm7
	movapd	%xmm15, %xmm8
	cmpltsd	\x, %xmm8
	andpd	%xmm8, %xmm7
	orpd	%xmm7, %xmm10
.endm

# STATE P, UO, FO : compute U (5) and F (5) from the cell state at P
.macro STATE P, UO, FO
	movsd	(\P), %xmm7
	movsd	8(\P), %xmm8
	movsd	16(\P), %xmm10
	movsd	24(\P), %xmm12
	movsd	%xmm7, \UO(%rsp)
	movapd	%xmm7, %xmm13
	mulsd	%xmm8, %xmm13
	movsd	%xmm13, \UO+8(%rsp)
	movapd	%xmm7, %xmm13
	mulsd	%xmm10, %xmm13
	movsd	%xmm13, \UO+16(%rsp)
	movapd	%xmm7, %xmm13
	mulsd	%xmm12, %xmm13
	movsd	%xmm13, \UO+24(%rsp)
	movapd	%xmm8, %xmm13
	mulsd	%xmm8, %xmm13
	movapd	%xmm10, %xmm14
	mulsd	%xmm10, %xmm14
	addsd	%xmm14, %xmm13
	movapd	%xmm12, %xmm14
	mulsd	%xmm12, %xmm14
	addsd	%xmm14, %xmm13
	movsd	.Lhalf(%rip), %xmm14
	mulsd	%xmm7, %xmm14
	mulsd	%xmm13, %xmm14
	addsd	48(\P), %xmm14
	movsd	%xmm14, \UO+32(%rsp)
	movapd	%xmm7, %xmm13
	mulsd	%xmm8, %xmm13
	movsd	%xmm13, \FO(%rsp)
	movapd	%xmm13, %xmm7
	mulsd	%xmm8, %xmm7
	addsd	32(\P), %xmm7
	movsd	%xmm7, \FO+8(%rsp)
	movapd	%xmm13, %xmm7
	mulsd	%xmm10, %xmm7
	movsd	%xmm7, \FO+16(%rsp)
	mulsd	%xmm12, %xmm13
	movsd	%xmm13, \FO+24(%rsp)
	addsd	32(\P), %xmm14
	mulsd	%xmm8, %xmm14
	movsd	%xmm14, \FO+32(%rsp)
.endm

spark_riemann:
	subq	$208, %rsp
	xorpd	%xmm15, %xmm15
	movq	%rdx, %r10
	leaq	56(%rsi), %r11
	xorl	%eax, %eax
.Lloop:
	movsd	(%r10), %xmm1
	movsd	32(%r10), %xmm2
	movsd	(%r11), %xmm3
	movsd	32(%r11), %xmm4
	xorpd	%xmm10, %xmm10
	CHK	%xmm1
	CHK	%xmm3
	CHK	%xmm2
	CHK	%xmm4
	movmskpd %xmm10, %edx
	testl	$1, %edx
	jz	.Lnormal
	movsd	%xmm15, (%r9)
	movsd	%xmm15, 8(%r9)
	movsd	%xmm15, 16(%r9)
	movsd	%xmm15, 24(%r9)
	movsd	%xmm15, 32(%r9)
	jmp	.Lnext
.Lnormal:
	movsd	8(%r10), %xmm5
	movsd	8(%r11), %xmm6
	movsd	40(%r10), %xmm7
	mulsd	%xmm2, %xmm7
	divsd	%xmm1, %xmm7
	sqrtsd	%xmm7, %xmm7
	movsd	40(%r11), %xmm8
	mulsd	%xmm4, %xmm8
	divsd	%xmm3, %xmm8
	sqrtsd	%xmm8, %xmm8
	movapd	%xmm5, %xmm9
	subsd	%xmm7, %xmm9
	movapd	%xmm6, %xmm10
	subsd	%xmm8, %xmm10
	minsd	%xmm10, %xmm9
	movapd	%xmm5, %xmm11
	addsd	%xmm7, %xmm11
	movapd	%xmm6, %xmm12
	addsd	%xmm8, %xmm12
	maxsd	%xmm12, %xmm11
	STATE	%r10, 0, 80
	STATE	%r11, 40, 120
	testq	%r8, %r8
	jz	.Lnonhyb
	cmpq	$0, (%rcx)
	jne	.Lhyb
	cmpq	$0, 8(%rcx)
	jne	.Lhyb
	jmp	.Lnonhyb
.Lhyb:
	ucomisd	%xmm15, %xmm9
	ja	.LcopyFL
	ucomisd	%xmm11, %xmm15
	ja	.LcopyFR
	movapd	%xmm11, %xmm12
	mulsd	%xmm9, %xmm12
	movapd	%xmm11, %xmm13
	subsd	%xmm9, %xmm13
	xorl	%esi, %esi
.Lhll:
	movapd	%xmm11, %xmm7
	mulsd	80(%rsp,%rsi), %xmm7
	movapd	%xmm9, %xmm8
	mulsd	120(%rsp,%rsi), %xmm8
	subsd	%xmm8, %xmm7
	movsd	40(%rsp,%rsi), %xmm8
	subsd	0(%rsp,%rsi), %xmm8
	mulsd	%xmm12, %xmm8
	addsd	%xmm8, %xmm7
	divsd	%xmm13, %xmm7
	movsd	%xmm7, (%r9,%rsi)
	addq	$8, %rsi
	cmpq	$40, %rsi
	jne	.Lhll
	jmp	.Lnext
.Lnonhyb:
	ucomisd	%xmm15, %xmm9
	jae	.LcopyFL
	movapd	%xmm11, %xmm7
	subsd	%xmm6, %xmm7		# nR
	movapd	%xmm9, %xmm8
	subsd	%xmm5, %xmm8		# nL
	movapd	%xmm3, %xmm10
	mulsd	%xmm6, %xmm10
	mulsd	%xmm7, %xmm10
	movapd	%xmm1, %xmm12
	mulsd	%xmm5, %xmm12
	mulsd	%xmm8, %xmm12
	subsd	%xmm12, %xmm10
	addsd	%xmm2, %xmm10
	subsd	%xmm4, %xmm10
	movapd	%xmm3, %xmm13
	mulsd	%xmm7, %xmm13
	movapd	%xmm1, %xmm14
	mulsd	%xmm8, %xmm14
	subsd	%xmm14, %xmm13
	divsd	%xmm13, %xmm10		# qs
	movapd	%xmm1, %xmm14
	mulsd	%xmm8, %xmm14
	movapd	%xmm10, %xmm13
	subsd	%xmm5, %xmm13
	mulsd	%xmm13, %xmm14
	addsd	%xmm2, %xmm14		# ps
	ucomisd	%xmm15, %xmm10
	jae	.Lleft
	ucomisd	%xmm15, %xmm11
	jae	.Lright
	jmp	.LcopyFR
.Lleft:
	movapd	%xmm9, %xmm12
	subsd	%xmm10, %xmm12		# dL
	movsd	0(%rsp), %xmm13
	mulsd	%xmm8, %xmm13
	divsd	%xmm12, %xmm13
	movsd	%xmm13, 160(%rsp)
	movapd	%xmm13, %xmm7
	mulsd	%xmm10, %xmm7
	movsd	%xmm7, 168(%rsp)
	movsd	16(%rsp), %xmm7
	mulsd	%xmm8, %xmm7
	divsd	%xmm12, %xmm7
	movsd	%xmm7, 176(%rsp)
	movsd	24(%rsp), %xmm7
	mulsd	%xmm8, %xmm7
	divsd	%xmm12, %xmm7
	movsd	%xmm7, 184(%rsp)
	movsd	32(%rsp), %xmm7
	mulsd	%xmm8, %xmm7
	divsd	%xmm12, %xmm7
	movapd	%xmm2, %xmm13
	mulsd	%xmm5, %xmm13
	mulsd	%xmm10, %xmm14
	subsd	%xmm13, %xmm14
	divsd	%xmm12, %xmm14
	addsd	%xmm14, %xmm7
	movsd	%xmm7, 192(%rsp)
	leaq	0(%rsp), %rdx
	jmp	.Lfinal
.Lright:
	movapd	%xmm11, %xmm12
	subsd	%xmm10, %xmm12		# dR
	movsd	40(%rsp), %xmm13
	mulsd	%xmm7, %xmm13
	divsd	%xmm12, %xmm13
	movsd	%xmm13, 160(%rsp)
	movapd	%xmm13, %xmm8
	mulsd	%xmm10, %xmm8
	movsd	%xmm8, 168(%rsp)
	movsd	56(%rsp), %xmm8
	mulsd	%xmm7, %xmm8
	divsd	%xmm12, %xmm8
	movsd	%xmm8, 176(%rsp)
	movsd	64(%rsp), %xmm8
	mulsd	%xmm7, %xmm8
	divsd	%xmm12, %xmm8
	movsd	%xmm8, 184(%rsp)
	movsd	72(%rsp), %xmm8
	mulsd	%xmm7, %xmm8
	divsd	%xmm12, %xmm8
	movapd	%xmm4, %xmm13
	mulsd	%xmm6, %xmm13
	mulsd	%xmm10, %xmm14
	subsd	%xmm13, %xmm14
	divsd	%xmm12, %xmm14
	addsd	%xmm14, %xmm8
	movsd	%xmm8, 192(%rsp)
	movapd	%xmm11, %xmm9
	leaq	40(%rsp), %rdx
.Lfinal:
	xorl	%esi, %esi
.Lfl:
	movsd	160(%rsp,%rsi), %xmm7
	subsd	(%rdx,%rsi), %xmm7
	mulsd	%xmm9, %xmm7
	addsd	80(%rdx,%rsi), %xmm7
	movsd	%xmm7, (%r9,%rsi)
	addq	$8, %rsi
	cmpq	$40, %rsi
	jne	.Lfl
	jmp	.Lnext
.LcopyFL:
	leaq	80(%rsp), %rdx
	jmp	.Lcopy
.LcopyFR:
	leaq	120(%rsp), %rdx
.Lcopy:
	movsd	(%rdx), %xmm7
	movsd	%xmm7, (%r9)
	movsd	8(%rdx), %xmm7
	movsd	%xmm7, 8(%r9)
	movsd	16(%rdx), %xmm7
	movsd	%xmm7, 16(%r9)
	movsd	24(%rdx), %xmm7
	movsd	%xmm7, 24(%r9)
	movsd	32(%rdx), %xmm7
	movsd	%xmm7, 32(%r9)
.Lnext:
	addq	$56, %r10
	addq	$56, %r11
	addq	$40, %r9
	addq	$8, %rcx
	incq	%rax
	cmpq	%rdi, %rax
	jle	.Lloop
	addq	$208, %rsp
	ret

	.section .rodata
	.align 8
.Lhalf:
	.double 0.5
	.section .note.GNU-stack,"",@progbits
