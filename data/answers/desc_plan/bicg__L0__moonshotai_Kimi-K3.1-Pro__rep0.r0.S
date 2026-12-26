	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	# Load the stack argument before changing the stack pointer.
	movq	8(%rsp), %r11		# r

	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n (rows remaining)
	movq	%rdx, %r14		# r14 = current A element
	movq	%rcx, %r15		# r15 = s
	movq	%r9, %rbx		# rbx = p
					# r8  = current q element
					# r11 = current r element

	movq	%rdi, %r9
	andq	$-4, %r9		# r9 = m rounded down to a multiple of 4

	# Initialize all m elements of s to zero.
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax		# j = 0

.Linit_vector:
	cmpq	%r9, %rax
	jge	.Linit_scalar
	vmovupd	%ymm0, (%r15,%rax,8)
	addq	$4, %rax
	jmp	.Linit_vector

.Linit_scalar:
	cmpq	%r12, %rax
	jge	.Lrow_loop
	vmovsd	%xmm0, (%r15,%rax,8)
	incq	%rax
	jmp	.Linit_scalar

.Lrow_loop:
	vxorpd	%ymm0, %ymm0, %ymm0	# four partial sums for q[i]
	vbroadcastsd	(%r11), %ymm1	# r[i] in every lane
	xorl	%eax, %eax		# j = 0

.Lrow_vector:
	cmpq	%r9, %rax
	jge	.Lreduce_q

	vmovupd	(%r14), %ymm2		# A[i*m+j .. j+3]
	vmovupd	(%rbx,%rax,8), %ymm3	# p[j .. j+3]

	# Accumulate A * p into the four q partial sums.
	vmulpd	%ymm3, %ymm2, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0

	# Update s with r[i] * A, retaining A in ymm2 until here.
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	(%r15,%rax,8), %ymm4
	vaddpd	%ymm2, %ymm4, %ymm4
	vmovupd	%ymm4, (%r15,%rax,8)

	addq	$32, %r14
	addq	$4, %rax
	jmp	.Lrow_vector

.Lreduce_q:
	# Reduce four q partial sums to the low scalar lane of xmm0.
	vextractf128	$1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

.Lrow_scalar:
	cmpq	%r12, %rax
	jge	.Lstore_q

	vmovsd	(%r14), %xmm2		# A[i*m+j]

	# q[i] += A[i*m+j] * p[j]
	vmulsd	(%rbx,%rax,8), %xmm2, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0

	# s[j] += r[i] * A[i*m+j]
	vmulsd	%xmm1, %xmm2, %xmm2
	vmovsd	(%r15,%rax,8), %xmm4
	vaddsd	%xmm2, %xmm4, %xmm4
	vmovsd	%xmm4, (%r15,%rax,8)

	addq	$8, %r14
	incq	%rax
	jmp	.Lrow_scalar

.Lstore_q:
	vmovsd	%xmm0, (%r8)
	addq	$8, %r8
	addq	$8, %r11
	decq	%r13
	jnz	.Lrow_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
