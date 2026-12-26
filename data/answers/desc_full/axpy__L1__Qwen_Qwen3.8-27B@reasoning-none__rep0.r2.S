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

	# Move a to a register we can use for broadcasting
	movsd %xmm0, %xmm1		# xmm1 = a

	# Broadcast a to ymm0 (4 copies)
	vbroadcastsd %xmm1, %ymm0	# ymm0 = [a, a, a, a]

	# rsi = x, rdx = y, rdi = n

	# Compute n / 4 and n % 4
	movq %rdi, %rax
	shrq $2, %rax		# rax = n / 4
	movq %rdi, %rcx
	andq $3, %rcx		# rcx = n % 4

	# Main AVX2 loop: process 4 doubles per iteration
	movq %rax, %rbx		# rbx = number of 4-element chunks
	jmp .avx2_loop_check

.avx2_loop_check:
	testq %rbx, %rbx
	jle .avx2_done

	# Load 4 doubles from x
	vmovupd (%rsi), %ymm1
	# Multiply by a (ymm0)
	vmulpd %ymm0, %ymm1, %ymm1	# ymm1 = a * x
	# Load 4 doubles from y
	vmovupd (%rdx), %ymm2
	# Add: a*x + y
	vaddpd %ymm1, %ymm2, %ymm2	# ymm2 = a*x + y
	# Store back to y
	vmovupd %ymm2, (%rdx)

	# Advance pointers by 32 bytes (4 doubles)
	addq $32, %rsi
	addq $32, %rdx

	decq %rbx
	jmp .avx2_loop_check

.avx2_done:
	# Handle remaining rcx elements (0 to 3) with scalar SSE2
	movq %rcx, %rbx
	jmp .scl_loop_check

.scl_loop_check:
	testq %rbx, %rbx
	jle .finish

	# Load x[i]
	movsd (%rsi), %xmm2
	# Multiply by a (xmm1)
	mulsd %xmm1, %xmm2		# xmm2 = a * x[i]
	# Add y[i]
	addsd (%rdx), %xmm2		# xmm2 = a*x[i] + y[i]
	# Store back to y
	movsd %xmm2, (%rdx)

	# Advance pointers by 8 bytes
	addq $8, %rsi
	addq $8, %rdx

	decq %rbx
	jmp .scl_loop_check

.finish:
	popq %rbx
	ret

	.size axpy, .-axpy
