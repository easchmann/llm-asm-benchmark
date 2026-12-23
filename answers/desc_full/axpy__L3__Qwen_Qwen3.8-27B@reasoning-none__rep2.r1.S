	.text
	.globl axpy
	.type axpy, @function

axpy:
	# System V AMD64 ABI:
	# %rdi = n (long)
	# %xmm0 = a (double)
	# %rsi = x (const double *)
	# %rdx = y (double *)

	# Save callee-saved registers we will use
	pushq %rbx
	movq %rdx, %rbx        # %rbx = y pointer
	movq %rdi, %rax        # %rax = n

	# Broadcast a into a YMM register for AVX processing
	vbroadcastsd %xmm0, %ymm0

	# Compute n / 4 and n % 4
	movq %rdi, %rcx
	shrq $2, %rcx           # %rcx = n / 4 (number of 4-element chunks)
	movq %rdi, %rdi
	andq $3, %rdi           # %rdi = n % 4 (remainder)

	# Set up pointers
	movq %rsi, %r8          # %r8 = x pointer

	# Process bulk: 4 doubles at a time
	cmpq $0, %rcx
	jle .Laxpy_done_bulk

.Laxpy_bulk_loop:
	# Load 4 doubles from x (32 bytes)
	vmovupd (%r8), %ymm1
	# Load 4 doubles from y (32 bytes)
	vmovupd (%rbx), %ymm2
	# ymm2 += ymm0 * ymm1
	vmulpd %ymm0, %ymm1, %ymm3
	vaddpd %ymm3, %ymm2, %ymm2
	# Store back to y
	vmovupd %ymm2, (%rbx)
	
	# Advance pointers
	addq $32, %r8
	addq $32, %rbx
	decq %rcx
	jne .Laxpy_bulk_loop

.Laxpy_done_bulk:
	# Now handle the remainder: n % 4 elements in %rdi
	cmpq $0, %rdi
	jle .Laxpy_done

.Laxpy_scalar_loop:
	# Load scalar x
	vmovsd (%r8), %xmm1
	# Load scalar y
	vmovsd (%rbx), %xmm2
	# y = a * x + y
	vmulsd %xmm0, %xmm1, %xmm3
	vaddsd %xmm3, %xmm2, %xmm2
	# Store y
	vmovsd %xmm2, (%rbx)
	
	# Advance
	addq $8, %r8
	addq $8, %rbx
	decq %rdi
	jne .Laxpy_scalar_loop

.Laxpy_done:
	vzeroupper
	popq %rbx
	ret

	.size axpy, .-axpy
