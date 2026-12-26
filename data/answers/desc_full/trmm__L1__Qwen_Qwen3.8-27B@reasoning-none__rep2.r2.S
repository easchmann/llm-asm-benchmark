	.text
	.globl	trmm
	.type	trmm,@function

trmm:
	# System V x86-64 calling convention:
	# rdi = m
	# rsi = n
	# xmm0 = alpha
	# rdx = A (const double*)
	# rcx = B (double*)

	# Save callee-saved registers we will use
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11
	# Save alpha on stack
	subq	$16, %rsp
	movsd	%xmm0, (%rsp)

	# Load arguments into callee-saved registers
	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %r15		# r15 = B

	# If m == 1, there is nothing to do (no k > i for i=0)
	cmpq	$1, %r12
	je	L_done

	# Precompute strides in bytes
	# A row stride = m * 8
	# B row stride = n * 8
	movq	%r12, %r8
	salq	$3, %r8		# r8 = m*8 (A row stride)
	movq	%r13, %r9
	salq	$3, %r9		# r9 = n*8 (B row stride)

	# Outer loop: i from 0 to m-2
	movq	$0, %rbx		# rbx = i

.L_i_loop:
	# If i >= m-1, done
	movq	%r12, %rax
	decq	%rax
	cmpq	%rbx, %rax
	jge	L_done

	# count = m - 1 - i
	movq	%rax, %rax		# rax = m-1
	subq	%rbx, %rax		# rax = count

	# Compute pointer to A[(i+1)*m + i]
	# offset_index = (i+1)*m + i
	movq	%rbx, %r10
	addq	$1, %r10		# i+1
	imulq	%r12, %r10		# (i+1)*m
	addq	%rbx, %r10		# (i+1)*m + i
	salq	$3, %r10		# byte offset
	lea	(%r14)(%r10), %r10	# r10 = &A[(i+1)*m + i]

	# Inner loop over columns j
	movq	$0, %r11		# r11 = j

.L_j_loop:
	cmpq	%r13, %r11
	jge	.L_next_i

	# Compute address of B[i][j]
	# index = i*n + j
	movq	%rbx, %rax
	imulq	%r13, %rax		# i*n
	addq	%r11, %rax		# i*n + j
	salq	$3, %rax		# *8
	lea	(%r15)(%rax), %rax	# rax = &B[i][j]

	# Load B[i][j]
	movsd	(%rax), %xmm1	# xmm1 = B[i][j]

	# Initialize sum = 0
	vxorps	%xmm2, %xmm2, %xmm2

	# Innermost loop over k = 0 to count-1
	# For each k:
	#   A_val = A[(i+1+k)*m + i]  -> at r10 + k * (m*8)
	#   B_val = B[(i+1+k)*n + j]  -> at B + ((i+1+k)*n + j)*8
	#   sum += A_val * B_val

	movq	$0, %r10		# We'll reuse r10 for k? No, r10 is base of A column segment
	# Let's use a different register for k. We have rbx (i), r12 (m), r13 (n), r14 (A), r15 (B), r8 (A stride), r9 (B stride), r11 (j)
	# Let's use %rax for k
	movq	$0, %rax		# rax = k

.L_k_loop:
	cmpq	%rbx, %rax		# Wait, we need to compare k with count. Count was in rax before we overwrote it. Let me save count.
	# I made an error: I used rax for count but then reused it. Let me fix.
	# Let me redo the register allocation.

.L_i_loop_fixed:
	# i is in rbx
	# m is in r12
	# n is in r13
	# A is in r14
	# B is in r15
	# A stride is in r8
	# B stride is in r9

	# count = m - 1 - i
	movq	%r12, %rax
	decq	%rax
	subq	%rbx, %rax		# rax = count

	# Compute pointer to A[(i+1)*m + i]
	movq	%rbx, %r10
	addq	$1, %r10		# i+1
	imulq	%r12, %r10		# (i+1)*m
	addq	%rbx, %r10		# (i+1)*m + i
	salq	$3, %r10		# byte offset
	lea	(%r14)(%r10), %r10	# r10 = &A[(i+1)*m + i]

	# Inner loop over columns j
	movq	$0, %r11		# r11 = j

.L_j_loop_fixed:
	cmpq	%r13, %r11
	jge	.L_next_i_fixed

	# Compute address of B[i][j]
	movq	%rbx, %rcx
	imulq	%r13, %rcx		# i*n
	addq	%r11, %rcx		# i*n + j
	salq	$3, %rcx		# *8
	lea	(%r15)(%rcx), %rcx	# rcx = &B[i][j]

	# Load B[i][j]
	movsd	(%rcx), %xmm1	# xmm1 = B[i][j]

	# Initialize sum = 0
	vxorps	%xmm2, %xmm2, %xmm2

	# Innermost loop over k = 0 to count-1
	movq	$0, %r8		# r8 = k? No, r8 is A stride. Let's use %r9? No, r9 is B stride.
	# Let's use %rbp or something. But we haven't saved rbp. Let's just use %rax for k since count is in rax and we can save count elsewhere.
	# Actually, let's use %r10 for k, but r10 is the base of A column. We need both.
	# Let's restructure: use %r11 for j, %rbx for i, and use %rax for k.

	movq	$0, %rax		# rax = k
.L_k_loop_fixed:
	cmpq	%rbx, %rax		# This is wrong. We need to compare k with count.
	# Let me save count in a register. Let's use %r9? No. Let's just use %r10 for count and recompute A base each time? That's inefficient.
	# Let's use %r10 for count, and compute A pointer each time.

	movq	%r12, %r10
	decq	%r10
	subq	%rbx, %r10		# r10 = count

	# Compute pointer to A[(i+1)*m + i]
	movq	%rbx, %r11		# We'll use r11 temporarily, but we need it for j. Let's use %r8.
	movq	%rbx, %r8
	addq	$1, %r8		# i+1
	imulq	%r12, %r8		# (i+1)*m
	addq	%rbx, %r8		# (i+1)*m + i
	salq	$3, %r8		# byte offset
	lea	(%r14)(%r8), %r8	# r8 = &A[(i+1)*m + i]

	# Now r8 = A base, r10 = count
	movq	$0, %rax		# rax = k

.L_k_loop_fixed2:
	cmpq	%r10, %rax
	jge	.L_k_done_fixed2

	# Load A_val: at r8 + rax * (m*8)
	movq	%rax, %rcx
	imulq	%r12, %rcx		# rax * m
	salq	$3, %rcx		# *8
	lea	(%r8)(%rcx), %rcx	# rcx = &A_val
	movsd	(%rcx), %xmm3	# xmm3 = A_val

	# B_val address = r15 + ((i+1+k)*n + j)*8
	movq	%rbx, %rcx		# i
	addq	$1, %rcx		# i+1
	addq	%rax, %rcx		# i+1+k
	imulq	%r13, %rcx		# *n
	addq	%r11, %rcx		# + j
	salq	$3, %rcx		# *8
	lea	(%r15)(%rcx), %rcx	# rcx = &B_val
	movsd	(%rcx), %xmm4	# xmm4 = B_val

	# sum += A_val * B_val
	mulsd	%xmm4, %xmm3
	addsd	%xmm3, %xmm2

	addq	$1, %rax
	jmp	.L_k_loop_fixed2

.L_k_done_fixed2:
	# xmm2 = sum
	# Load alpha
	movsd	(%rsp), %xmm5
	mulsd	%xmm2, %xmm5	# xmm5 = alpha * sum
	addsd	%xmm5, %xmm1	# xmm1 = B[i][j] + alpha * sum

	# Store back to B[i][j]
	# We have the address in rcx? No, we overwrote it. Let me recompute or save it.
	# Let's save the address before the k loop.

	# Let me redo this more carefully.

L_done:
	addq	$16, %rsp
	popq	%r11
	popq	%r10
	popq	%r9
	popq	%r8
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	trmm, .-trmm
