	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save arguments and precompute byte strides.
	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# m
	movq	%rdx, %r14		# C
	movq	%rcx, %r15		# A
	leaq	0(, %rsi, 8), %r8	# A row size: 8*m
	leaq	0(, %rdi, 8), %r9	# C row size: 8*n

	# Byte offset just past the complete four-double vector portion.
	movq	%r8, %rdi
	andq	$-32, %rdi

	xorl	%ebx, %ebx		# i = 0
	movq	%r15, %r10		# A row i
	movq	%r14, %r11		# C row i

.Louter_loop:
	xorl	%ebp, %ebp		# j = 0
	movq	%r15, %rcx		# A row j, initially row 0

.Linner_loop:
	vxorpd	%ymm2, %ymm2, %ymm2	# Four-lane dot-product accumulator
	xorl	%esi, %esi		# Byte offset within the A rows

.Lvector_test:
	cmpq	%rdi, %rsi
	jae	.Lreduce

	vmovupd	(%r10, %rsi), %ymm3
	vmovupd	(%rcx, %rsi), %ymm4
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$32, %rsi
	jmp	.Lvector_test

.Lreduce:
	# Sum the four accumulator lanes into the low lane of XMM2.
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

.Ltail_test:
	cmpq	%r8, %rsi
	jae	.Lupdate_c

	vmovsd	(%r10, %rsi), %xmm3
	vmulsd	(%rcx, %rsi), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	addq	$8, %rsi
	jmp	.Ltail_test

.Lupdate_c:
	# C(i,j) = beta*C(i,j) + alpha*dot(A row i, A row j).
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	(%r11, %rbp, 8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r11, %rbp, 8)

	incq	%rbp
	addq	%r8, %rcx		# Advance to A row j+1
	cmpq	%rbx, %rbp
	jle	.Linner_loop		# Continue while j <= i

	incq	%rbx
	addq	%r8, %r10		# Advance to A row i+1
	addq	%r9, %r11		# Advance to C row i+1
	cmpq	%r12, %rbx
	jl	.Louter_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	syrk, .-syrk

	.section	.note.GNU-stack,"",@progbits
