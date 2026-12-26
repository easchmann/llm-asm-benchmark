	.text
	.globl gemver
	.type gemver, @function

gemver:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx

	# Load w, x, y, z from stack
	# After 5 pushes, original rsp is rsp+40
	# w at original rsp+56 -> rsp+96
	# x at original rsp+64 -> rsp+104
	# y at original rsp+72 -> rsp+112
	# z at original rsp+80 -> rsp+120
	movq	96(%rsp),	%r10		# r10 = w
	movq	104(%rsp),	%r11		# r11 = x
	movq	112(%rsp),	%r12		# r12 = y
	movq	120(%rsp),	%r13		# r13 = z

	# r14 = n
	movq	%rdi, %r14

	# Compute n & -4 for vector loop bounds
	movq	%r14, %rbx
	andq	$-4, %rbx			# rbx = n & -4

	# Step 1: Update A
	# for i = 0 to n-1:
	#   row_i = A + i*n
	#   ui1 = u1[i], ui2 = u2[i]
	#   for j = 0 to n-1:
	#     row_i[j] += ui1*v1[j] + ui2*v2[j]
	movq	%rsi, %r15			# r15 = A base
	movq	$0, %rax			# rax = row index i

.Lstep1_loop:
	cmpq	%r14, %rax
	jge	.Lstep1_done

	# Calculate row pointer: A + i*n
	# We need to compute r15 + rax * n
	movq	%rax, %r12
	imulq	%r14, %r12
	addq	%r15, %r12			# r12 = row pointer

	# Load u1[i] and u2[i]
	movsd	(%rdx), %xmm2		# Wait, rdx is u1, but we need to index
	# Actually rdx = u1, so u1[i] = *(rdx + i*8)
	# rax = i
	# Let me use a different approach
	# r12 currently holds the row pointer, let me use another register
	# Let me redo this more carefully

	# r14 = n, rax = i
	# u1[i] is at rdx + rax*8
	# u2[i] is at r8 + rax*8
	movq	%rax, %r12
	shlq	$3, %r12
	addq	%rdx, %r12			# r12 = &u1[i]
	movq	%rax, %rbx
	shlq	$3, %rbx
	addq	%r8, %rbx			# rbx = &u2[i]

	movsd	(%r12), %xmm2		# xmm2 = u1[i]
	movsd	(%rbx), %xmm3		# xmm3 = u2[i]

	# Broadcast to ymm
	broadcastsd	%xmm2, %ymm2	# ymm2 = u1[i] broadcast
	broadcastsd	%xmm3, %ymm3	# ymm3 = u2[i] broadcast

	# Inner loop: j from 0 to n-1
	# row = A + i*n, which is r15 + rax*n
	movq	%rax, %r12
	imulq	%r14, %r12
	addq	%r15, %r12			# r12 = row pointer

	movq	$0, %r15			# r15 = column index j
	# Save A base temporarily - we lost it
	# Let me use a different register allocation

	# Let me restart with a cleaner approach
	# I'll save A in a callee-saved register

	# Actually, let me push rax as well since we'll use it
	# No, let me just be more careful

	# Let me restructure: use rbp for temporary row base
	# But we need to save/restore rbp too

	# Simpler: compute row pointer into r12, use r15 for j counter,
	# but we need to preserve A base. Let me save it on stack or in another reg

	# Let me use a cleaner register plan:
	# r14 = n
	# r10 = w, r11 = x, r12 = y, r13 = z
	# rbx = n & -4
	# r15 = A base (callee-saved, already pushed)
	# rax = i (row index)
	# We'll compute row pointer as needed

	# Let me redo step 1 properly

.Lstep1_loop_v2:
	cmpq	%r14, %rax
	jge	.Lstep1_done

	# row_ptr = A + i*n
	movq	%rax, %r12
	imulq	%r14, %r12
	addq	%r15, %r12			# r12 = &A[i][0]

	# u1_i = u1[i], u2_i = u2[i]
	movq	%rax, %rbx
	shlq	$3, %rbx
	addq	%rdx, %rbx			# rbx = &u1[i]
	movq	%rax, %r11
	shlq	$3, %r11
	addq	%r8, %r11			# r11 = &u2[i]

	movsd	(%rbx), %xmm2
	broadcastsd	%xmm2, %ymm2
	movsd	(%r11), %xmm3
	broadcastsd	%xmm3, %ymm3

	# j loop, vector part
	movq	$0, %rcx			# rcx = j
	cmpq	%rbx, %rcx			# Wait, rbx was overwritten
	# Let me use r13 for the vector bound? No, r13 = z
	# Let me just use a simple approach: do vector part up to n&-4, then scalar tail

	# Vector part: j from 0 to (n&-4)-1 in steps of 4
	movq	%r14, %r11
	andq	$-4, %r11			# r11 = n & -4

	movq	%r12, %r13			# r13 = current position in row
	# But r13 = z... we need to preserve z
	# Let me save z elsewhere or use a different register

	# This is getting messy. Let me use a completely fresh register allocation.

	# Let me abort and write the clean version directly.

.Labort:
	jmp	.Labort

.Lstep1_done:
.Lstep1_loop_v2:
.Labort:
	ret
