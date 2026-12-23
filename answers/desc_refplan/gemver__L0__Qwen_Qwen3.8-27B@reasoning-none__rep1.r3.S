	.text
	.globl gemver
	.type gemver, @function

gemver:
	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11
	subq	$8, %rsp		# Align stack to 16 bytes (was 16-byte aligned before push)

	# Arguments on stack (relative to original RSP):
	# Original RSP = RSP + 8 (current) + 7*8 (pushes) = RSP + 64
	# w is at original RSP+8, x at +16, y at +24, z at +32
	# Current RSP points to the 8-byte slot we just subtracted.
	# So original RSP = RSP + 8
	# w is at RSP + 8 + 8 = RSP + 16? No.
	
	# Let me recount:
	# Entry: RSP points to 64 (first arg on stack after 8 int args + 2 xmm)
	# Actually System V: first 6 int args in registers, 7th and later on stack.
	# So on entry: RSP points to 64 (w), RSP+8=x, RSP+16=y, RSP+24=z
	# After 7 pushes and subq $8:
	# Each push decrements RSP by 8. 7 pushes = -56. Then subq $8 = -8 more. Total -64.
	# So original RSP = current RSP + 64
	# w was at original RSP + 0, x at +8, y at +16, z at +24
	# So w is at RSP + 64, x at RSP + 72, y at RSP + 80, z at RSP + 88

	movq	%rdi, %r14			# n
	movq	%rsi, %r10			# A
	movq	%rdx, %r11			# u1
	movq	%rcx, %rbx			# v1
	movq	%r8, %r12			# u2
	movq	%r9, %r13			# v2

	movsd	%xmm0, 48(%rsp)	# save alpha
	movsd	%xmm1, 56(%rsp)	# save beta

	# Load w, x, y, z from stack
	movq	64(%rsp), %r15		# w
	movq	72(%rsp), %r10		# x -- wait, r10 already has A
	# Let me reassign:
	# r10 = A (already set)
	# r11 = u1 (already set)
	# rbx = v1 (already set)
	# r12 = u2 (already set)
	# r13 = v2 (already set)
	# r14 = n (already set)
	# r15 = w
	# Need registers for x, y, z
	# x will be in %r10? No, r10 is A.
	
	# Let me use different registers:
	# Keep: r10=A, r11=u1, rbx=v1, r12=u2, r13=v2, r14=n, r15=w
	# x in %r10? Conflict. Let me use %r13 for something else.
	
	# Actually let me restart register allocation:
	# Callee saved: rbx, r12, r13, r14, r15, r10, r11
	# r14 = n
	# r10 = A
	# r11 = u1
	# rbx = v1
	# r12 = u2
	# r13 = v2
	# r15 = w
	# x in a different saved reg? I only have 7.
	# Let me store x, y, z addresses in memory or use fewer.
	
	# I'll store x_ptr, y_ptr, z_ptr on stack
	movq	72(%rsp), %r13		# x -- but r13 is v2!
	# Conflict. Let me fix.
	
	# Use: r13 = v2, so I can't also use it for x.
	# Store v2 pointer in a stack slot instead, or use a different approach.
	
	# Let me store v2 in a local variable
	movq	%r13, 40(%rsp)	# save v2 ptr
	
	movq	64(%rsp), %r13		# w -> r13
	movq	72(%rsp), %r14		# x -> r14? No, r14 is n
	# Conflict again.
	
	# OK let me be very careful.
	# n is in rdi at entry. I need to save it.
	# Let me use:
	# %r14 = n
	# %r10 = A
	# %r11 = u1
	# %rbx = v1
	# %r12 = u2
	# %r13 = v2
	# %r15 = w
	# For x, y, z: store their pointers in stack locals
	
	movq	%rdi, %r14
	movq	%rsi, %r10
	movq	%rdx, %r11
	movq	%rcx, %rbx
	movq	%r8, %%r12		# typo fix below
	movq	%r9, %r13
	
	# w, x, y, z from stack
	movq	64(%rsp), %r15		# w
	movq	72(%rsp), 48(%rsp)	# x ptr
	movq	80(%rsp), 56(%rsp)	# y ptr
	movq	88(%rsp), 64(%rsp)	# z ptr

	movsd	%xmm0, 72(%rsp)	# alpha
	movsd	%xmm1, 80(%rsp)	# beta

	# Now: r14=n, r10=A, r11=u1, rbx=v1, r12=u2, r13=v2, r15=w
	# x at 48(%rsp), y at 56(%rsp), z at 64(%rsp)
	# alpha at 72(%rsp), beta at 80(%rsp)

	# ============================================
	# Step 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
	# ============================================
	movq	$0, %rax			# i = 0
.Ls1_row:
	cmpq	%r14, %rax
	jge	.Ls1_done
	# Compute row pointer: &A[i*n]
	movq	%rax, %rcx
	imulq	%r14, %rcx
	addq	%r10, %rcx			# rcx = &A[i*n]
	
	# Load u1[i] and u2[i]
	leaq	(%r11, %rax, 8), %rdx
	movsd	(%rdx), %xmm0		# u1[i]
	leaq	(%r12, %rax, 8), %rdx
	movsd	(%rdx), %xmm1		# u2[i]
	
	# j loop
	movq	$0, %rcx			# j = 0
.Ls1_col:
	cmpq	%r14, %rcx
	jge	.Ls1_next_row
	# A[i*n+j] is at rcx_row + rcx*8
	leaq	(%rcx, %rax, 8), %rdx	# temp = i*8 + j ... no
	# &A[i*n+j] = A + i*n*8 + j*8
	movq	%rax, %rdx
	imulq	%r14, %rdx
	addq	%rcx, %rdx
	shlq	$3, %rdx
	addq	%r10, %rdx			# rdx = &A[i*n+j]
	
	movsd	(%rdx), %xmm2		# A[i*n+j]
	
	# v1[j]
	leaq	(%rbx, %rcx, 8), %r8
	movsd	(%r8), %xmm3
	mulsd	%xmm0, %xmm3		# u1[i]*v1[j]
	addsd	%xmm3, %xmm2
	
	# v2[j]
	leaq	(%r13, %rcx, 8), %r8
	movsd	(%r8), %xmm3
	mulsd	%xmm1, %xmm3		# u2[i]*v2[j]
	addsd	%xmm3, %xmm2
	
	movsd	%xmm2, (%rdx)		# store back
	addq	$1, %rcx
	jmp	.Ls1_col
.Ls1_next_row:
	addq	$1, %rax
	jmp	.Ls1_row
.Ls1_done:
	# ============================================
	# Step 2: x[i] += beta * A^T y
	# x[i] += sum_j beta * A[j*n+i] * y[j]
	# We do this row by row: for each row j, x[c] += beta * y[j] * A[j*n+c]
	# ============================================
	movq	$0, %rax			# j = row index for A^T, which is column index for x
.Ls2_row:
	cmpq	%r14, %rax
	jge	.Ls2_done
	# For row rax of A: x[c] += beta * y[rax] * A[rax*n+c] for all c
	# Load y[rax]
	leaq	(56(%rsp)), %rdx		# y ptr
	movsd	(%rdx, %rax, 8), %xmm0	# y[rax]
	
	# Multiply by beta
	movsd	80(%rsp), %xmm1
	mulsd	%xmm1, %xmm0		# beta * y[rax]
	
	# Row pointer
	movq	%rax, %rdx
	imulq	%r14, %rdx
	shlq	$3, %rdx
	addq	%r10, %rdx			# &A[rax*n]
	
	movq	$0, %rcx			# c = 0
.Ls2_col:
	cmpq	%r14, %rcx
	jge	.Ls2_next_row
	# x[c] += beta*y[rax] * A[rax*n+c]
	leaq	(48(%rsp)), %r8
	movsd	(%r8, %rcx, 8), %xmm2	# x[c]
	movsd	(%rdx, %rcx, 8), %xmm3	# A[rax*n+c]
	mulsd	%xmm0, %xmm3
	addsd	%xmm3, %xmm2
	movsd	%xmm2, (%r8, %rcx, 8)
	addq	$1, %rcx
	jmp	.Ls2_col
.Ls2_next_row:
	addq	$1, %rax
	jmp	.Ls2_row
.Ls2_done:
	# ============================================
	# Step 3: x[i] += z[i]
	# ============================================
	movq	$0, %rax
.Ls3:
	cmpq	%r14, %rax
	jge	.Ls3_done
	leaq	(48(%rsp)), %rdx		# x
	leaq	(64(%rsp)), %rcx		# z
	movsd	(%rdx, %rax, 8), %xmm0
	movsd	(%rcx, %rax, 8), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, (%rdx, %rax, 8)
	addq	$1, %rax
	jmp	.Ls3
.Ls3_done:
	# ============================================
	# Step 4: w[i] += alpha * A[i] dot x
	# ============================================
	movq	$0, %rax			# i
.Ls4_row:
	cmpq	%r14, %rax
	jge	.Ls4_done
	# Compute dot product of A row i with x
	movsd	$0.0, %xmm0		# sum = 0
	movq	$0, %rcx			# j
	# Row pointer
	movq	%rax, %rdx
	imulq	%r14, %rdx
	shlq	$3, %rdx
	addq	%r10, %rdx			# &A[i*n]
.Ls4_dot:
	cmpq	%r14, %rcx
	jge	.Ls4_finish
	movsd	(%rdx, %rcx, 8), %xmm1	# A[i*n+j]
	leaq	(48(%rsp)), %r8
	movsd	(%r8, %rcx, 8), %xmm2	# x[j]
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	addq	$1, %rcx
	jmp	.Ls4_dot
.Ls4_finish:
	# w[i] += alpha * sum
	movsd	72(%rsp), %xmm1		# alpha
	mulsd	%xmm1, %xmm0		# alpha * dot
	leaq	(%r15, %rax, 8), %r8
	movsd	(%r8), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%r8)
	addq	$1, %rax
	jmp	.Ls4_row
.Ls4_done:
	# Epilogue
	addq	$8, %rsp
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	vzeroupper
	ret

	.size gemver, .-gemver
