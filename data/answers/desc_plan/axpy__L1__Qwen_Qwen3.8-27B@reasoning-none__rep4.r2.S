	.text
	.globl axpy
	.type axpy, @function

axpy:
	# System V AMD64 ABI:
	# rdi: n (long)
	# xmm0: a (double)
	# rsi: x (const double *)
	# rdx: y (double *)

	# Load a from xmm0 into a 64-bit register (a is in the lower 64 bits of xmm0)
	# Actually, we can just use vbroadcastsd from memory or from an xmm register.
	# Let's broadcast a to ymm0 for vector operations.
	vbroadcastsd ymm0, (%rsp)  # placeholder, we'll fix this

	# Correct approach: a is passed in xmm0. We can broadcast from xmm0.
	vbroadcastsd ymm0, xmm0

	# Vector loop: process 4 doubles per iteration while count >= 4
vector_loop:
	cmpq $4, %rdi
	jl scalar_loop

	# Load 4 doubles from x
	vmovupd ymm1, (%rsi)

	# Load 4 doubles from y
	vmovupd ymm2, (%rdx)

	# Multiply x by a
	vmulpd ymm1, ymm1, ymm0

	# Add y: ymm1 = a*x + y
	vaddpd ymm1, ymm1, ymm2

	# Store result back to y
	vmovupd (%rdx), ymm1

	# Advance pointers by 32 bytes (4 doubles * 8 bytes)
	addq $32, %rsi
	addq $32, %rdx

	# Decrease count by 4
	subq $4, %rdi

	# Continue vector loop if still >= 4 elements
	cmpq $4, %rdi
	jge vector_loop

	# Scalar loop for remaining 0-3 elements
scalar_loop:
	cmpq $0, %rdi
	jle done

	# Load x[i] as scalar
	movsd (%rsi), %xmm1

	# Load y[i] as scalar
	movsd (%rdx), %xmm2

	# Multiply x by a (xmm0 still holds a)
	mulsd %xmm0, %xmm1

	# Add y: xmm1 = a*x + y
	addsd %xmm2, %xmm1

	# Store result to y
	movsd %xmm1, (%rdx)

	# Advance pointers by 8 bytes (1 double)
	addq $8, %rsi
	addq $8, %rdx

	# Decrement count
	decq %rdi

	# Continue scalar loop if count > 0
	cmpq $0, %rdi
	jg scalar_loop

done:
	vzeroupper
	ret

	.size axpy, .-axpy
	.section .note.GNU-stack,"",@progbits
