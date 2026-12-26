	.text
	.globl axpy
	.type axpy, @function
axpy:
	# System V ABI:
	#   rdi = n (long)
	#   xmm0 = a (double)
	#   rsi = x
	#   rdx = y
	#
	# We want to compute: y[i] = a * x[i] + y[i]
	#
	# Strategy:
	# - Handle alignment: align x and y to 32-byte boundaries (2 doubles) or 64-byte (4 doubles) for AVX2.
	# - Process the head (unaligned) elements one by one or with scalar SSE2.
	# - Process the middle with AVX2 (4 doubles at a time) if n is large enough.
	# - Process the tail one by one.
	#
	# Let's use AVX2 to process 4 doubles at a time.
	# Each iteration processes 4 doubles from x, 4 from y, and updates 4 in y.
	# That's 32 bytes per vector.
	#
	# Steps:
	# 1. Save a in a register (ymm0).
	# 2. Compute how many elements to process before alignment.
	# 3. Process head.
	# 4. Compute main loop count (multiple of 4).
	# 5. Main loop with AVX2.
	# 6. Process tail (remaining 1-3 elements).
	#
	# We need to be careful about alignment. We'll align to 32 bytes (4 doubles).
	#
	# Let's first handle the head so that both x and y are aligned to 32 bytes.
	# Actually, we need to align the pointer to 32-byte boundary. The number of
	# elements to process in the head is the minimum of n and the number needed to align both x and y.
	# But it's simpler to just process element by element until both are aligned.
	#
	# Let's compute:
	#   offset_x = (32 - (x % 32)) % 32  / 8 = number of doubles to skip in x to align
	#   offset_y = (32 - (y % 32)) % 32  / 8 = number of doubles to skip in y to align
	#   head = min(n, max(offset_x, offset_y))? No, we need both to be aligned, so head = min(n, offset_x + offset_y)? No.
	#
	# Actually, we just need to process elements until both pointers are 32-byte aligned.
	# The number of elements to process in the head is the minimum n such that
	# (x + 8*k) % 32 == 0 AND (y + 8*k) % 32 == 0.
	# This is equivalent to finding the smallest k >= 0 such that k is a solution.
	# But it's easier to just process one element at a time until both are aligned.
	# Since n can be large, this head is at most 7 + 7 = 14 elements? No, at most 31/8 = 3.875, so at most 4 for each, but they share the same count.
	# Actually, the maximum number of scalar operations for alignment is at most 7 (if we align to 16 bytes) or 15 (if 32 bytes). Let's just do it in a loop.
	#
	# Let's use a simpler approach:
	# 1. Save a in ymm0.
	# 2. head = 0
	# 3. While n > 0 and (x % 32 != 0 or y % 32 != 0):
	#      do scalar y[0] = a*x[0] + y[0]
	#      x++, y++, n--, head++
	# 4. Now x and y are aligned to 32 bytes.
	# 5. main_count = n / 4 * 4  (number of elements we can process with AVX2)
	# 6. tail = n % 4
	# 7. Main loop: for i in 0..main_count/4:
	#      vloadu? No, we're aligned, so vload
	#      vmulpd, vaddpd, vstore
	# 8. Tail: process remaining 1-3 elements scalar.
	#
	# Let's code this.

	# Prologue: save callee-saved registers if we use them. We'll use r8, r9, r10, r11 maybe.
	# Actually, let's just use r8, r9, r10 as scratch.
	# We need to save rbx, r12-r15, rbp if we use them. Let's try to use only r8-r11 and xmm/ymm registers.
	# But we need to preserve rdi, rsi, rdx across calls? No, we don't call any function.
	# We need to preserve callee-saved registers: rbx, rbp, r12-r15.
	# We'll use r8, r9, r10, r11 as scratch (caller-saved).
	
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %rbp

	movq %rdi, %r12	# r12 = n
	movq %rsi, %r13	# r13 = x
	movq %rdx, %r14	# r14 = y
	# a is in xmm0, let's copy it to ymm0
	vmovsd %xmm0, %xmm1	# xmm1 = a
	vbroadcastsd %xmm1, %ymm0  # ymm0 = [a, a, a, a]

	# Handle head: process until both x and y are 32-byte aligned
	# or n becomes 0.
	# We'll use a loop.

	# Save n in r12, x in r13, y in r14

	# Head loop:
1:
	cmpq $0, %r12
	jle 2f
	# Check alignment
	movq %r13, %r8
	shrl $5, %r8	# r8 = x / 32
	movq %r13, %r9
	shrl $5, %r9
	mull $32, %r8	# r8 = (x / 32) * 32
	subq %r8, %r9	# Wait, this doesn't work. Let me redo.
	
	# Let me compute x % 32 and y % 32
	movq %r13, %r8
	andq $31, %r8	# r8 = x % 32
	movq %r14, %r9
	andq $31, %r9	# r9 = y % 32
	cmpq $0, %r8
	jne 3f
	cmpq $0, %r9
	jne 3f
	# Both aligned, exit head loop
	jmp 2f
3:
	# Do one scalar operation
	vmovsd (%r13), %xmm2	# xmm2 = x[0]
	vmulsd %xmm1, %xmm2, %xmm2  # xmm2 = a * x[0]
	vmovsd (%r14), %xmm3	# xmm3 = y[0]
	vaddsd %xmm2, %xmm3, %xmm3  # xmm3 = a*x[0] + y[0]
	vmovsd %xmm3, (%r14)	# y[0] = ...
	addq $8, %r13	# x++
	addq $8, %r14	# y++
	decq %r12	# n--
	jmp 1b

2:
	# Now x and y are aligned (or n == 0)
	# Compute main loop count
	movq %r12, %r15	# r15 = remaining n
	andq $3, %r15	# r15 = n % 4
	# main_count = n - (n % 4)
	movq %r12, %rbx
	subq %r15, %rbx	# rbx = main_count (number of elements to process with AVX2)
	# Number of AVX2 iterations = rbx / 4
	shrl $2, %rbx	# rbx = main_count / 4 = number of iterations

	# Main loop with AVX2
4:
	testq %rbx, %rbx
	jle 5f
	vmovupd 0*32(%r13), %ymm1	# Actually, since aligned, we can use vmovupd or vmovapd. Let's use vmovupd for safety.
	vmovupd 0*32(%r14), %ymm2
	vmulpd %ymm0, %ymm1, %ymm1	# ymm1 = a * x[0:3]
	vaddpd %ymm2, %ymm1, %ymm1	# ymm1 = a*x[0:3] + y[0:3]
	vmovupd %ymm1, 0*32(%r14)	# y[0:3] = ...
	addq $32, %r13	# x += 4 doubles
	addq $32, %r14	# y += 4 doubles
	decq %rbx
	jmp 4b

5:
	# Tail: process r15 elements (0 to 3)
	testq %r15, %r15
	jz 6f
	# Process one by one
6:
	cmpq $0, %r15
	jle 7f
	vmovsd (%r13), %xmm2
	vmulsd %xmm1, %xmm2, %xmm2
	vmovsd (%r14), %xmm3
	vaddsd %xmm2, %xmm3, %xmm3
	vmovsd %xmm3, (%r14)
	addq $8, %r13
	addq $8, %r14
	decq %r15
	jmp 6b

7:
	# Epilogue
	popq %rbp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size axpy, .-axpy
	.section .note.GNU-stack,"",@progbits
