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

	# We'll use AVX2 for 256-bit operations if possible.
	# Let's process in chunks. For simplicity and correctness,
	# we can do a scalar loop for the remainder and vectorized for the main body.
	# But let's first handle the tail scalar, then vectorize the head.

	# Strategy: 
	#   1. If n < 8, do all scalar.
	#   2. Otherwise, process (n % 8) elements from the end scalar? 
	#      Actually, easier: process from beginning, do 8-wide AVX vector loads.
	#      Let's do: process 8 * (n / 8) elements with AVX2, then remaining n % 8 scalar.
	#      But we need to make sure alignment? AVX2 unaligned loads are fine (VMOVDQU).

	# Let's use AVX2: 256-bit vectors, 4 doubles each.
	# So process 4 doubles at a time with AVX2, or 8 with two? 
	# Actually, 4 doubles per 256-bit register. Let's do 4-wide.
	# Or we could do 8-wide with two registers. Let's keep it simple: 4-wide AVX2.

	# Actually, let me reconsider. SSE2 does 2 doubles per 128-bit.
	# AVX2 does 4 doubles per 256-bit. Let's use AVX2 with 4-element vectors.

	# Save a in a register
	movsd %xmm0, %xmm1		# a is in xmm1

	# rsi = x, rdx = y
	# rdi = n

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
	# Using AVX2: vfmadd231pd or vmulpd + vaddpd
	# Since we need y = a*x + y, we can do:
	#   vmovupd  (x), %ymm0
	#   vmulpd   %ymm0, %ymm1, %ymm0   # ymm0 = x * a  (ymm1 has a broadcast? No, a is in xmm1, need to broadcast)

	# Actually, %xmm1 contains a as a scalar double. For AVX2, we need it broadcast to all 4 lanes.
	# Let's broadcast a to ymm2:
	vmovsd %xmm1, %xmm2     # low 64 bits of xmm2 = a
	vunpcklpd %xmm2, %xmm2  # xmm2 = [a, a] (128-bit)
	vbroadcastsd %xmm2, %ymm2  # ymm2 = [a, a, a, a]

	# Now loop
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
	# These are the last rcx elements of the original arrays
	# Wait, we processed the first (n/4)*4 elements. The remaining are at the end.
	# But actually, we should process the remainder from the beginning if we went head-first.
	# Let me reconsider: we should process the full 4-chunks from the start, then the remainder.
	# After the AVX2 loop, rsi and rdx point to the next unprocessed element, which is the start of the remainder.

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
