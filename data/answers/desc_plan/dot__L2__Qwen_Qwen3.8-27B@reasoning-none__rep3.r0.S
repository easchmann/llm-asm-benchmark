	.text
	.globl dot
	.type dot, @function

dot:
	# rdi = n, rsi = x, rdx = y
	# Return value in xmm0

	# Save callee-saved registers we might need? 
	# Actually, we use r8, r9 which are caller-saved.
	# We use rsi, rdx (caller-saved in callee context? No, rsi and rdx are argument registers, caller-saved for the callee to use as needed, but since they are inputs, we can destroy them).
	# Wait, in System V AMD64 ABI:
	# Caller-saved: rax, rcx, rdx, rsi, rdi, r8-r11, xmm0-xmm15
	# Callee-saved: rbx, rbp, r12-r15
	# So we can destroy rdi, rsi, rdx, rcx, r8-r11, xmm0-xmm15 freely.
	# We don't need to save any callee-saved registers if we stick to the plan.

	# Handle n == 0 case (though spec says n >= 1, good for robustness)
	test %rdi, %rdi
	jz .Lreturn_zero

	# Calculate end pointers
	# rax = n
	mov %rdi, %rax
	shl $3, %rax       # rax = n * 8
	add %rsi, %rax     # rax = end_x
	mov %rax, %r8

	mov %rdi, %rax
	shl $3, %rax       # rax = n * 8
	add %rdx, %rax     # rax = end_y
	mov %rax, %r9

	# Initialize 4 YMM accumulators to 0
	vxorpd %ymm0, %ymm0, %ymm0
	vxorpd %ymm1, %ymm1, %ymm1
	vxorpd %ymm2, %ymm2, %ymm2
	vxorpd %ymm3, %ymm3, %ymm3

	# Scalar tail accumulator (for the last 0-3 elements)
	# We'll use xmm8 for tail sum, initialized to 0
	vxorps %xmm8, %xmm8, %xmm8

	# Main loop: process 4 doubles at a time
	# Check if at least 4 elements remain
.Lmain_loop:
	subq $32, %r8
	cmp %rsi, %r8
	jb .Lmain_loop_done   # if r8 < rsi, less than 4 elements left

	# Load 4 doubles from x and y
	vmovupd (%rsi), %ymm4
	vmovupd (%rdx), %ymm5
	vmulpd %ymm5, %ymm4, %ymm4
	vaddpd %ymm4, %ymm0, %ymm0

	# Process next 4? No, the plan said 4 accumulators in rotation.
	# But the above only processed 4 elements with 1 accumulator.
	# To use 4 accumulators, we need to process 16 elements per iteration.
	# Let's restructure the main loop to process 16 elements.

.Lmain_loop_start:
	subq $128, %r8
	cmp %rsi, %r8
	jb .Lmain_loop_done   # if less than 16 elements left, break

	# Iteration 1: elements 0-3, use ymm0
	vmovupd (%rsi), %ymm4
	vmovupd (%rdx), %ymm5
	vmulpd %ymm5, %ymm4, %ymm4
	vaddpd %ymm4, %ymm0, %ymm0

	# Iteration 2: elements 4-7, use ymm1
	vmovupd 32(%rsi), %ymm4
	vmovupd 32(%rdx), %ymm5
	vmulpd %ymm5, %ymm4, %ymm4
	vaddpd %ymm4, %ymm1, %ymm1

	# Iteration 3: elements 8-11, use ymm2
	vmovupd 64(%rsi), %ymm4
	vmovupd 64(%rdx), %ymm5
	vmulpd %ymm5, %ymm4, %ymm4
	vaddpd %ymm4, %ymm2, %ymm2

	# Iteration 4: elements 12-15, use ymm3
	vmovupd 96(%rsi), %ymm4
	vmovupd 96(%rdx), %ymm5
	vmulpd %ymm5, %ymm4, %ymm4
	vaddpd %ymm4, %ymm3, %ymm3

	addq $128, %rsi
	addq $128, %rdx

	jmp .Lmain_loop_start

.Lmain_loop_done:
	# r8 was decremented by 128 in the last failed check, so add back 128 to restore end_x
	# Wait, the check was: r8 = end_x - 128. If r8 < rsi, we break.
	# But r8 is now end_x - 128. We need the correct remaining count.
	# Actually, the loop decrements r8 at the top. If the condition fails, r8 is end_x - 128.
	# We need to recover the true end_x for the tail loop.
	# Let's just recalculate end_x from the original rsi? No, rsi has changed.
	# Better: keep a separate end pointer that is not modified, or adjust.
	# Let's use a different approach: store end_x in r8, and use a separate counter or just compare with r8-128.
	# Revised main loop:

.Lmain_loop_v2:
	mov %r8, %rax
	subq $128, %rax
	cmp %rsi, %rax
	jb .Lmain_loop_done_v2

	vmovupd (%rsi), %ymm4
	vmovupd (%rdx), %ymm5
	vmulpd %ymm5, %ymm4, %ymm4
	vaddpd %ymm4, %ymm0, %ymm0

	vmovupd 32(%rsi), %ymm4
	vmovupd 32(%rdx), %ymm5
	vmulpd %ymm5, %ymm4, %ymm4
	vaddpd %ymm4, %ymm1, %ymm1

	vmovupd 64(%rsi), %ymm4
	vmovupd 64(%rdx), %ymm5
	vmulpd %ymm5, %ymm4, %ymm4
	vaddpd %ymm4, %ymm2, %ymm2

	vmovupd 96(%rsi), %ymm4
	vmovupd 96(%rdx), %ymm5
	vmulpd %ymm5, %ymm4, %ymm4
	vaddpd %ymm4, %ymm3, %ymm3

	addq $128, %rsi
	addq $128, %rdx

	jmp .Lmain_loop_v2

.Lmain_loop_done_v2:
	# Now rsi, rdx point to the start of the remaining elements (0-15 elements left)
	# Process the remaining elements in the tail.
	# We can process up to 15 elements. Let's do it in chunks of 4, then scalar.

	# Check if 4 more elements
.Ltail_4:
	mov %r8, %rax
	subq $32, %rax
	cmp %rsi, %rax
	jb .Ltail_scalar

	vmovupd (%rsi), %ymm4
	vmovupd (%rdx), %ymm5
	vmulpd %ymm5, %ymm4, %ymm4
	vaddpd %ymm4, %ymm0, %ymm0
	addq $32, %rsi
	addq $32, %rdx
	jmp .Ltail_4

.Ltail_scalar:
	# Process remaining 0-3 elements scalarly
.Ltail_scalar_loop:
	mov %r8, %rax
	cmp %rsi, %rax
	je .Lreduce

	vmovsd (%rsi), %xmm6
	vmovsd (%rdx), %xmm7
	vmulsd %xmm7, %xmm6, %xmm6
	vaddsd %xmm6, %xmm8, %xmm8

	addq $8, %rsi
	addq $8, %rdx
	jmp .Ltail_scalar_loop

.Lreduce:
	# Reduce the 4 YMM accumulators
	vaddpd %ymm1, %ymm0, %ymm0
	vaddpd %ymm3, %ymm2, %ymm2
	vaddpd %ymm2, %ymm0, %ymm0

	# Horizontal sum of ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd %xmm1, %xmm0, %xmm0

	# Sum the two doubles in xmm0
	vmovhlps %xmm0, %xmm1
	vaddpd %xmm1, %xmm0, %xmm0

	# Add tail sum
	vaddsd %xmm8, %xmm0, %xmm0

	mov %xmm0, %xmm0  # Ensure result is in xmm0
	vzeroupper
	ret

.Lreturn_zero:
	vxorpd %xmm0, %xmm0, %xmm0
	vzeroupper
	ret

	.size dot, .-dot
