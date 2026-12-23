	.globl scal
	.text
	.type scal, @function

scal:
	# Arguments:
	# %rdi = n
	# %xmm0 = a (passed in SSE register per System V)
	# %rsi = x (pointer)

	movq	%rdi, %rcx          # counter = n
	movq	%rsi, %r8           # current pointer

	# Check if n is at least 1
	cmpq	$1, %rcx
	jb	.Ldone                # if n < 1, do nothing

.Lloop:
	movsd	(%r8), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, (%r8)
	addq	$8, %r8
	decq	%rcx
	jne	.Lloop

.Ldone:
	ret
	.size scal, .-scal
