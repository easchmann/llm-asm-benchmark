	.text
	.globl syrk
	.type syrk, @function
syrk:
	# Prologue: save callee-saved registers
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$40, %rsp				# allocate space for alpha, beta

	# Save alpha and beta
	movsd	%xmm0, 0(%rsp)			# alpha
	movsd	%xmm1, 8(%rsp)			# beta

	# Move arguments to callee-saved registers
	movq	%rdi, %r12				# n
	movq	%rsi, %r13				# m
	movq	%r8,  %r14				# C
	movq	%r9,  %r15				# A

	# i = 0
	xorl	%ebx, %ebx

OuterLoop:
	cmpq	%r12, %rbx				# i < n ?
	jge	Done

	# C_row = C + i*n*8
	movq	%rbx, %rax
	imulq	%r12, %rax
	leaq	(%r14,%rax,8), %r10		# r10 = &C[i][0]

	# A_i = A + i*m*8
	movq	%rbx, %rax
	imulq	%r13, %rax
	leaq	(%r15,%rax,8), %r8		# r8 = &A[i][0]

	# j = 0
	xorl	%ebp, %ebp

InnerLoop:
	cmpq	%rbx, %rbp				# j <= i ?
	jg	InnerEnd

	# A_j = A + j*m*8
	movq	%rbp, %rax
	imulq	%r13, %rax
	leaq	(%r15,%rax,8), %rcx		# rcx = &A[j][0]

	# C_ij = C_row + j*8
	leaq	(%r10,%rbp,8), %r9		# r9 = &C[i][j]

	# Dot product of A[i][*] and A[j][*]
	vxorpd	%ymm0, %ymm0, %ymm0	# zero accumulator

	# main vector loop for k modulo 4
	movq	%r13, %rax
	andq	$-4, %rax				# limit = m & ~3
	xorl	%r11d, %r11d			# k = 0

LoopK4:
	cmpq	%rax, %r11
	jge	TailK
	vmovupd	(%r8,%r11,8), %ymm1
	vfmadd231pd (%rcx,%r11,8), %ymm1, %ymm0
	addq	$4, %r11
	jmp	LoopK4

TailK:
	# horizontal sum of ymm0 -> xmm0[0]
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# scalar tail for remaining k < m
	cmpq	%r13, %r11
	jge	AfterTail
TailScalarLoop:
	vmovsd	(%r8,%r11,8), %xmm1
	vmulsd	(%rcx,%r11,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r11
	cmpq	%r13, %r11
	jl	TailScalarLoop

AfterTail:
	# result = beta * C[i][j] + alpha * dot
	vmovsd	8(%rsp), %xmm2			# beta
	vmulsd	(%r9), %xmm2, %xmm2		# beta * C[i][j]

	vmovsd	0(%rsp), %xmm3			# alpha
	vmulsd	%xmm0, %xmm3, %xmm0		# alpha * dot

	vaddsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9)			# store back

	incq	%rbp
	jmp	InnerLoop

InnerEnd:
	incq	%rbx
	jmp	OuterLoop

Done:
	# Epilogue
	addq	$40, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
