	.text
	.globl nrm2
	.type nrm2, @function
nrm2:
	pushq	%rbp
	movq	%rsp, %rbp
	# Arguments: %rdi = n, %rsi = x (double pointer)
	# Return value in %xmm0 (sqrt result)

	# Check if n == 0 (though problem says n >= 1, handle edge case)
	movq	%rdi, %rcx
	testq	%rcx, %rcx
	je	.Ldone

	# Initialize sum to 0.0
	movsd	$0.0, %xmm0

	# Loop over elements
	# We'll process one element at a time for simplicity, or vectorize.
	# Let's do a simple loop first, then optimize.
	
	# Actually, let's do a straightforward scalar loop for correctness,
	# but the problem allows AVX. Let's do a scalar loop first for simplicity.
	
.Lloop_start:
	movq	%rcx, %rax
	sall	%rax, 3		# rax = rcx * 8 (byte offset)
	movsd	(%rsi,%rax), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	decq	%rcx
	jne	.Lloop_start

	sqrtsd	%xmm0, %xmm0

.Ldone:
	popq	%rbp
	ret

	.size nrm2, .-nrm2
	.section .note.GNU-stack,"",@progbits
