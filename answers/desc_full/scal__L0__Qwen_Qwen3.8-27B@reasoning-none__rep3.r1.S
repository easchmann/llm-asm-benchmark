	.text
	.globl scal
	.type scal, @function
scal:
	# System V ABI for void scal(long n, double a, double *x):
	#   rdi = n
	#   xmm0 = a
	#   rsi = x (pointer)

	# rdi = n
	# xmm0 = a
	# rsi = x

	testq   %rdi, %rdi
	jle     .Ldone

	# xmm0 holds 'a', we'll use it throughout.
	# rsi = pointer to x
	# rdi = n (loop counter)

	# We'll process elements. Let's use a simple loop.
	# Since n is at least 1, we can enter the loop.

.Lloop:
	# Load x[i], multiply by a, store back.
	movsd   (%rsi), %xmm1
	mulsd   %xmm0, %xmm1
	movsd   %xmm1, (%rsi)
	addq    $8, %rsi
	decq    %rdi
	jne     .Lloop

.Ldone:
	ret

	.size scal, .-scal
	.section .note.GNU-stack,"",@progbits
