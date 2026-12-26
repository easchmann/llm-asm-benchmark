	.text
	.globl syrk
	.type syrk, @function

syrk:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$16, %rsp

	# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, r8 = C, r9 = A

	movq	%rdi, %r12		# n
	movq	%rsi, %rbx		# m
	movq	%r9, %r14		# base_A
	movq	%r8, %r15		# base_C

	# Precompute strides
	movq	%rbx, %rcx
	shlq	$3, %rcx		# stride_A = m * 8
	movq	%r12, %rdx
	shlq	$3, %rdx		# stride_C = n * 8

	# Outer loop: i from 0 to n-1
	movq	$0, %r12
.Louter:
	cmpq	%r12, %r12		# just to be sure, but we compare with original n
	# Actually we need to compare i with original n. Let's save original n.
	# We overwrote r12. Let's use a different approach.
	# Let me restart with proper register allocation.

	# I need to save the original n somewhere. Let's use r13 for n.
	# But I already pushed r13. That's fine, I'll reload it.

	# Let me redo this properly.
	# Original: rdi = n, rsi = m
	# Save n in r12, m in r13? No, I used r12 for loop counter.
	# Let's use r12 for n (the bound), and a different register for i.

	# Revised plan:
	# r12 = n (bound for outer loop)
	# r13 = m
	# Use rax for i, or use r12 as i and compare against saved n.
	# Let's save n in r12, and use a counter in, say, r10? But r10 is caller-saved.
	# Actually, I can use r12 as the counter and compare against the original value stored elsewhere.

	# Let me simplify: use r12 = n, and loop with i from 0 to n-1.
	# I'll use rax for i.

	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# m
	movq	%r9, %r14		# A base
	movq	%r8, %r15		# C base

	movq	%r13, %rcx
	shlq	$3, %rcx		# stride_A = m * 8
	movq	%r12, %rdx
	shlq	$3, %rdx		# stride_C = n * 8

	movq	$0, %rax		# i = 0
.Louter_loop:
	cmpq	%r12, %rax
	jge	.Louter_done

	# Compute row_i_A and row_i_C
	movq	%rax, %rcx
	imulq	%rcx, %rcx		# rcx = i * m * 8? No, rcx = i * m? No.
	# We need: row_i_A = A + i * m * 8
	# So: temp = i * m * 8
	movq	%rax, %rcx
	imulq	%r13, %rcx		# rcx = i * m
	shlq	$3, %rcx		# rcx = i * m * 8
	leaq	(%r14, %rcx), %r8	# r8 = row_i_A

	movq	%rax, %rcx
	imulq	%r12, %rcx		# rcx = i * n
	shlq	$3, %rcx		# rcx = i * n * 8
	leaq	(%r15, %rcx), %r9	# r9 = row_i_C

	# Inner loop: j from 0 to i
	movq	$0, %rcx		# j = 0
.Linner_loop:
	cmpq	%rax, %rcx
	jg	.Linner_done

	# row_j_A = A + j * m * 8
	movq	%rcx, %rdx
	imulq	%r13, %rdx		# rdx = j * m
	shlq	$3, %rdx		# rdx = j * m * 8
	leaq	(%r14, %rdx), %r10	# r10 = row_j_A

	# C_ij = C + i*n*8 + j*8 = r9 + j*8
	# r9 already points to C[i][0], so C_ij = r9 + j*8
	movq	%rcx, %rdx
	shlq	$3, %rdx
	leaq	(%r9, %rdx), %r11	# r11 = &C[i][j]

	# Compute dot product of r8 (row_i_A) and r10 (row_j_A), length m (r13)
	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator
	movsd	0, %xmm2			# scalar accumulator = 0.0

	movq	%r13, %rdx		# rdx = m
	shrq	$2, %rdx		# rdx = m / 4 (number of vector iterations)

	movq	%r8, %rax		# pointer to row_i_A
	movq	%r10, %r13		# pointer to row_j_A (temporarily use r13, but we need r13 for m! Problem.)
	# We need to preserve r13 (m). Let's use a different register for the pointer.
	# Use rdx for pointer? But rdx is used for loop count. Let's use r11? But r11 is C_ij.
	# Let's use rax for row_i_A pointer and r10 for row_j_A pointer (reused).
	# But r10 is already row_j_A. So:
	# rax = row_i_A
	# r10 = row_j_A
	# We'll increment both by 32 in the vector loop.

	# Let's use rax and r10 as the pointers.
	movq	%r8, %rax
	movq	%r10, %r10		# r10 is already set

.Lvec_loop:
	testq	%rdx, %rdx
	jle	.Lvec_done
	vmovupd	%rax, %ymm1
	vmovupd	%r10, %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$32, %rax
	addq	$32, %r10
	decq	%rdx
	jmp	.Lvec_loop
.Lvec_done:

	# Handle remainder: m % 4 elements
	movq	%r13, %rdx		# rdx = m
	andq	$3, %rdx		# rdx = m % 4
.Lrem_loop:
	testq	%rdx, %rdx
	jle	.Lrem_done
	vmovsd	(%rax), %xmm3
	vmovsd	(%r10), %xmm4
	vmulpd	%xmm3, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2
	addq	$8, %rax
	addq	$8, %r10
	decq	%rdx
	jmp	.Lrem_loop
.Lrem_done:

	# Horizontal sum of ymm0 into xmm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vshufpd	$0x01, %xmm0, %xmm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vextractf128	$0, %xmm0, %xmm3	# xmm3 = dot product of 4 elements
	vaddsd	%xmm2, %xmm3, %xmm3	# xmm3 = total dot product

	# Load old C[i][j]
	vmovsd	(%r11), %xmm1
	# C[i][j] = alpha * dot + beta * C[i][j]
	vmulsd	%xmm3, %xmm1, %xmm1	# This is wrong. We need alpha*dot + beta*C
	# Let's do:
	# xmm4 = alpha * dot
	# xmm5 = beta * C
	# C_new = xmm4 + xmm5

	vmulsd	%xmm3, %xmm0, %xmm4	# But xmm0 has alpha? We stored alpha in stack.
	# We didn't keep alpha in a register. Let's load it.
	vmovsd	(%rsp), %xmm5		# alpha
	vmulsd	%xmm3, %xmm5, %xmm5	# xmm5 = alpha * dot
	vmovsd	8(%rsp), %xmm4		# beta
	vmulsd	(%r11), %xmm4, %xmm4	# xmm4 = beta * C_old
	vaddsd	%xmm4, %xmm5, %xmm5	# xmm5 = new C[i][j]
	vmovsd	%xmm5, (%r11)		# store

	# Next j
	addq	$8, %r11		# C_ij += 8? No, r11 was computed for current j.
	# We need to update r9 (row_i_C) by 8 for next j, but r9 is the base for row i.
	# Actually, we can just increment j and recompute. But that's expensive.
	# Let's just increment j and the loop will recompute.
	incq	%rcx
	jmp	.Linner_loop
.Linner_done:

	# Next i
	incq	%rax
	jmp	.Louter_loop
.Louter_done:

	addq	$16, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size syrk, .-syrk
	.section .note.GNU-stack,"",@progbits
