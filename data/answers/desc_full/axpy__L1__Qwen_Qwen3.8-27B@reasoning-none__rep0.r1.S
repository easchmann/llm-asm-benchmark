	.text
	.globl axpy
	.type axpy, @function

axpy:
	# Arguments (System V ABI):
	#   %rdi = n (long)
	#   %xmm0 = a (double)
	#   %rsi = x (const double *)
	#   %rdx = y (double *)

	# Save callee-saved registers we use: %rbx
	pushq %rbx

	# Save a in a register
	movsd %xmm0, %xmm1		# a is in xmm1

	# rsi = x, rdx = y
	# rdi = n

	# We'll use AVX2 for 256-bit operations.
	# Broadcast a to ymm2:
	vbroadcastsd %xmm1, %ymm2  # ymm2 = [a, a, a, a]

	# We'll use rbx for loop counter
	movq %rdi, %rbx

	# First, handle n % 4 elements from the beginning scalarly
	# Actually, let's handle the tail (n mod 4) at the end.
	# Process full groups of 4 first.

	# Compute n / 4
	movq %rdi, %rax
	shrq $2, %rax		# rax = n / 4
	# Remainder: n & 3
	movq %rdi, %rcx
	andq $3, %rcx		# rcx = n % 4

	# Now loop for rax iterations, each processing 4 elements
	# Using AVX2: vmulpd + vaddpd
	movq %rax, %rbx		# rbx = n/4 iterations
	jmp .avx2_loop_check

.avx2_loop_check:
	testq %rbx, %rbx
	jle .avx2_done

	# In loop:
	# Load 4 doubles from x
	vmovupd (%rsi), %ymm0
	# Multiply by a
	vmulpd %ymm0, %ymm2, %ymm0	# ymm0 = x * a
	# Load 4 doubles from y
	vmovupd (%rdx), %ymm1
	# Add
	vaddpd %ymm1, %ymm0, %ymm0	# ymm0 = a*x + y
	# Store back to y
	vmovupd %ymm0, (%rdx)

	# Advance pointers
	addq $32, %rsi		# 4 doubles * 8 bytes
	addq $32, %rdx
	decq %rbx
	jmp .avx2_loop_check

.avx2_done:
	# Now handle the remaining rcx elements (0 to 3) scalarly
	# Process rcx scalar elements
	movq %rcx, %rbx
	# a is in xmm1
.scl_loop:
	testq %rbx, %rbx
	jle .finish

	movsd (%rsi), %xmm0		# load x[i]
	mulsd %xmm1, %xmm0		# x[i] * a
	addsd (%rdx), %xmm0		# + y[i]
	movsd %xmm0, (%rdx)		# store y[i]

	addq $8, %rsi
	addq $8, %rdx
	decq %rbx
	jmp .scl_loop

.finish:
	popq %rbx
	ret

	.size axpy, .-axpy
