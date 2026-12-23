	.text
	.globl scal
	.type scal, @function
scal:
	# Parameters (System V AMD64 ABI):
	# rdi = n (long)
	# xmm0 = a (double)
	# rsi = x (double *)
	#
	# Need to compute: x[i] = a * x[i] for i in [0, n)

	movq	%rdi, %r8		# save n in r8
	movq	%rsi, %rcx		# save x pointer in rcx
	# xmm0 = a, keep it

	# Loop: process one element at a time
	# Using a simple loop with cmp/jl (signed compare for long)
	movq	$0, %rax		# i = 0

.Lloop:
	cmpq	%rax, %r8		# if i >= n, exit
	jge	.Ldone

	# Load x[i] = *(double*)(x + i*8)
	movsd	8(%rcx, %rax, 8), %xmm1
	# Multiply by a
	mulsd	%xmm0, %xmm1
	# Store back
	movsd	%xmm1, 8(%rcx, %rax, 8)

	incq	%rax
	jmp	.Lloop

.Ldone:
	ret

	.size scal, .-scal
