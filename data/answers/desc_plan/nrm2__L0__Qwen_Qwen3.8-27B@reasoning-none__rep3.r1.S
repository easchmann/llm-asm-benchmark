	.text
	.globl nrm2
	.type nrm2, @function

nrm2:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rcx		# rcx = n
	# Initialize s to 0.0
	andps	%xmm0, %xmm0	# s = 0.0

	# i = 0
	movq	$0, %rax

.Lloop:
	cmpq	%rcx, %rax
	je	.Ldone

	# address = x + i*8
	# %rsi = x
	# Compute x[i] = *(%rsi + %rax*8)
	# We'll use lea to get the address
	leaq	(%rsi, %rax, 8), %r12

	# Load x[i]
	movsd	(%r12), %xmm1

	# x[i] * x[i]
	mulsd	%xmm1, %xmm1

	# s += x[i]*x[i]
	addsd	%xmm1, %xmm0

	# i++
	incl	%rax

	jmp	.Lloop

.Ldone:
	# sqrt(s)
	sqrtsd	%xmm0, %xmm0

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size nrm2, .-nrm2
