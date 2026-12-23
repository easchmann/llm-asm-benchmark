	.text
	.globl axpy
	.type axpy, @function

axpy:
	# System V calling convention:
	#   %rdi = n (long)
	#   %xmm0 = a (double)
	#   %rsi = x (const double *)
	#   %rdx = y (double *)

	# Check if n is 0
	cmpq $0, %rdi
	je .Laxpy_done

	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rdi, %r12      # n
	movq %rsi, %r13      # x
	movq %rdx, %r14      # y

	# Save a in a callee-saved XMM register to preserve it
	# %xmm3 is callee-saved in System V for 64-bit
	vmovsd %xmm0, %xmm3

	# Compute number of 8-wide (256-bit) chunks
	movq %r12, %r15
	shr $3, %r15          # r15 = n / 8

	# Splat a into ymm2
	vbroadcastsd %xmm3, %ymm2

	# Vector loop for chunks of 8 doubles
	movq $0, %rax
.Laxpy_vec_loop:
	cmpq %r15, %rax
	je .Laxpy_vec_end

	vmovupd (%r13), %ymm0
	vmulpd %ymm2, %ymm0, %ymm0
	vmovupd (%r14), %ymm1
	vaddpd %ymm0, %ymm1, %ymm0
	vmovupd %ymm0, (%r14)

	addq $64, %r13
	addq $64, %r14
	addq $1, %rax
	jmp .Laxpy_vec_loop

.Laxpy_vec_end:
	# Remainder: n % 8 elements
	movq %r12, %rbx
	andq $7, %rbx

	cmpq $0, %rbx
	je .Laxpy_done

	# Scalar loop for remaining elements
	# a is in xmm3
.Laxpy_scalar_loop:
	cmpq $0, %rbx
	je .Laxpy_done

	vmovsd (%r13), %xmm1      # x[i]
	vmulsd %xmm3, %xmm1, %xmm1  # a * x[i]
	vaddsd (%r14), %xmm1, %xmm1  # y[i] + a*x[i]
	vmovsd %xmm1, (%r14)       # store y[i]

	addq $8, %r13
	addq $8, %r14
	subq $1, %rbx
	jmp .Laxpy_scalar_loop

.Laxpy_done:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size axpy, .-axpy
