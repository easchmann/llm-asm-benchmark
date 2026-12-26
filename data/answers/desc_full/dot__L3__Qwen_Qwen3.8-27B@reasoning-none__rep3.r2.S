	.text
	.globl dot
	.type dot, @function

dot:
	# Arguments (System V AMD64 ABI):
	# %rdi = n (long)
	# %rsi = x (const double *)
	# %rdx = y (const double *)
	# Return value in %xmm0

	# Load n
	movq %rdi, %rcx        # %rcx = n (loop counter)

	# Check if n is 0 (though spec says n >= 1, handle gracefully)
	cmpq $0, %rcx
	jle .done              # if n <= 0, return 0.0

	# Initialize accumulator to 0.0
	pxor %xmm0, %xmm0     # %xmm0 = 0.0 (this will be the scalar accumulator)

	# Reset counter to n
	movq %rdi, %rcx
	jmp .loop_test

.loop_body:
	# Load x[i] and y[i]
	movsd (%rsi), %xmm1
	movsd (%rdx), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0

	# Advance pointers
	addq $8, %rsi
	addq $8, %rdx

.loop_test:
	decq %rcx
	jne .loop_body

.done:
	ret

	.size dot, .-dot
