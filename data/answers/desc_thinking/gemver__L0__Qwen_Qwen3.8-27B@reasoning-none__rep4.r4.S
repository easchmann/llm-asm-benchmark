	.text
	.globl gemver
	.type gemver, @function

# Function:
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V x86-64 calling convention:
# rdi  = n
# xmm0 = alpha
# xmm1 = beta
# rdx  = A
# rcx  = u1
# r8   = v1
# r9   = u2
# [rsp+0]  = v2
# [rsp+8]  = w
# [rsp+16] = x
# [rsp+24] = y
# [rsp+32] = z

gemver:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	subq	$16, %rsp

	# Stack arguments (relative to rbp):
	# [rbp+8]  = v2
	# [rbp+16] = w
	# [rbp+24] = x
	# [rbp+32] = y
	# [rbp+40] = z

	movq	8(%rbp), %r13		# v2
	movq	16(%rbp), %r14		# w
	movq	24(%rbp), %rbx		# x
	movq	32(%rbp), %r12		# y
	movq	40(%rbp), %r15		# z

	# Now:
	# rdi  = n
	# rdx  = A
	# rcx  = u1
	# r8   = v1
	# r9   = u2
	# r13  = v2
	# r14  = w
	# rbx  = x
	# r12  = y
	# r15  = z
	# xmm0 = alpha
	# xmm1 = beta

	# Save alpha and beta to stack
	movsd	%xmm0, 8(%rsp)		# alpha at [rsp+8]
	movsd	%xmm1, 16(%rsp)		# beta at [rsp+16]

	# n is in rdi; save it
	movq	%rdi, %r10

	# Check if n == 0
	cmpq	$0, %r10
	jle	.Lend

	# ============ Part 1: ============
	# for i in 0..n-1:
	#   for j in 0..n-1:
	#     A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]

	movq	$0, %r11			# r11 = i

.Lpart1_outer:
	cmpq	%r10, %r11
	jge	.Lpart2

	# Load u1[i] and u2[i]
	movsd	(%rcx,%r11,8), %xmm4		# u1[i]
	movsd	(%r9,%r11,8), %xmm5		# u2[i]

	# Row base element offset: i * n
	movq	%r11, %rax
	imulq	%r10, %rax			# rax = i * n

	movq	$0, %rsi			# rsi = j

.Lpart1_inner:
	cmpq	%r10, %rsi
	jge	.Lpart1_next_i

	# Load v1[j] and v2[j]
	movsd	(%r8,%rsi,8), %xmm6		# v1[j]
	mulsd	%xmm4, %xmm6			# u1[i] * v1[j]
	movsd	(%r13,%rsi,8), %xmm7		# v2[j]
	mulsd	%xmm5, %xmm7			# u2[i] * v2[j]
	addsd	%xmm7, %xmm6			# u1[i]*v1[j] + u2[i]*v2[j]

	# A[i*n+j] += xmm6
	movq	%rax, %r11			# temporarily use r11 for index
	addq	%rsi, %r11			# r11 = i*n + j
	movsd	(%rdx,%r11,8), %xmm7		# load old A[i*n+j]
	addsd	%xmm6, %xmm7			# old + sum
	movsd	%xmm7, (%rdx,%r11,8)		# store back

	incq	%rsi
	jmp	.Lpart1_inner

.Lpart1_next_i:
	# Restore r11 to i
	movq	%r10, %r11
	# We need to recover i. Since r10 is n, we can't.
	# Let's keep i in a different register.
	# Actually, we should have kept i in a dedicated register.
	# Let's restructure: use r11 for i, and use rax for row offset.
	# But we clobbered r11. Let's just reload i by keeping it.
	# Actually, let's just increment r11 at the top.
	# The issue is that r11 was clobbered. Let's fix by keeping i in r11 and using a different register for the index.
	# Let's restart Part 1 with better register management.

	# I'll rewrite Part 1 to keep i in r11 and use rax for the row offset, and use a temporary register for the element index.
	# Actually, let's just move i to a register that we don't clobber.
	# Let's use: r11 = i, rax = row offset (i*n), rsi = j, and for the element index, we can compute it on the fly.
	# But we need to be careful. Let's just use rdx+row+j*8 for the address.
	# Actually, let's just do:
	#   addr = rdx + (i*n + j)*8 = rdx + rax + rsi*8
	# We can use lea.

	# Let's just redo Part 1 properly.
	movq	$0, %r11
	jmp	.Lpart1_loop

.Lpart1_loop:
	cmpq	%r10, %r11
	jge	.Lpart2

	movsd	(%rcx,%r11,8), %xmm4
	movsd	(%r9,%r11,8), %xmm5
	movq	%r11, %rax
	imulq	%r10, %rax		# rax = i*n

	movq	$0, %rsi
.Lpart1_inner2:
	cmpq	%r10, %rsi
	jge	.Lpart1_loop_end

	movsd	(%r8,%rsi,8), %xmm6
	mulsd	%xmm4, %xmm6
	movsd	(%r13,%rsi,8), %xmm7
	mulsd	%xmm5, %xmm7
	addsd	%xmm7, %xmm6

	# Address: A + (i*n + j)*8 = rdx + rax + rsi*8
	lea	(%rdx,%rax,1), %r11		# r11 = A + i*n (byte offset? no, element offset)
	# Actually, we want element index. Let's just compute:
	movq	%rax, %r11
	addq	%rsi, %r11
	movsd	(%rdx,%r11,8), %xmm7
	addsd	%xmm6, %xmm7
	movsd	%xmm7, (%rdx,%r11,8)

	incq	%rsi
	jmp	.Lpart1_inner2

.Lpart1_loop_end:
	incq	%r11
	jmp	.Lpart1_loop

.Lpart2:
	# ============ Part 2: ============
	# for i in 0..n-1:
	#   x[i] += beta * sum_{j=0}^{n-1} A[j*n+i] * y[j]

	movq	$0, %r11			# r11 = i

.Lpart2_outer:
	cmpq	%r10, %r11
	jge	.Lpart3

	# Accumulator for dot product
	xorps	%xmm6, %xmm6		# sum = 0

	movq	$0, %rsi			# rsi = j

.Lpart2_inner:
	cmpq	%r10, %rsi
	jge	.Lpart2_end_i

	# Compute element index: j*n + i
	movq	%rsi, %rax
	imulq	%r10, %rax			# rax = j*n
	addq	%r11, %rax			# rax = j*n + i

	movsd	(%rdx,%rax,8), %xmm7		# A[j*n+i]
	movsd	(%r12,%rsi,8), %xmm4		# y[j]
	mulsd	%xmm7, %xmm4			# A[j*n+i] * y[j]
	addsd	%xmm4, %xmm6			# accumulate

	incq	%rsi
	jmp	.Lpart2_inner

.Lpart2_end_i:
	# x[i] += beta * sum
	movsd	16(%rsp), %xmm4		# beta
	mulsd	%xmm6, %xmm4			# beta * sum
	movsd	(%rbx,%r11,8), %xmm5		# old x[i]
	addsd	%xmm4, %xmm5			# x[i] + beta*sum
	movsd	%xmm5, (%rbx,%r11,8)		# store back

	incq	%r11
	jmp	.Lpart2_outer

.Lpart3:
	# ============ Part 3: ============
	# for i in 0..n-1:
	#   x[i] += z[i]

	movq	$0, %r11

.Lpart3_loop:
	cmpq	%r10, %r11
	jge	.Lpart4

	movsd	(%r15,%r11,8), %xmm4	# z[i]
	movsd	(%rbx,%r11,8), %xmm5	# old x[i]
	addsd	%xmm4, %xmm5		# x[i] + z[i]
	movsd	%xmm5, (%rbx,%r11,8)	# store back

	incq	%r11
	jmp	.Lpart3_loop

.Lpart4:
	# ============ Part 4: ============
	# for i in 0..n-1:
	#   w[i] += alpha * sum_{j=0}^{n-1} A[i*n+j] * x[j]

	movq	$0, %r11			# r11 = i

.Lpart4_outer:
	cmpq	%r10, %r11
	jge	.Lend

	xorps	%xmm6, %xmm6		# sum = 0
	movq	$0, %rsi			# rsi = j

.Lpart4_inner:
	cmpq	%r10, %rsi
	jge	.Lpart4_end_i

	# Compute element index: i*n + j
	movq	%r11, %rax
	imulq	%r10, %rax			# rax = i*n
	addq	%rsi, %rax			# rax = i*n + j

	movsd	(%rdx,%rax,8), %xmm7		# A[i*n+j]
	movsd	(%rbx,%rsi,8), %xmm4		# x[j]
	mulsd	%xmm7, %xmm4			# A[i*n+j] * x[j]
	addsd	%xmm4, %xmm6			# accumulate

	incq	%rsi
	jmp	.Lpart4_inner

.Lpart4_end_i:
	# w[i] += alpha * sum
	movsd	8(%rsp), %xmm4		# alpha
	mulsd	%xmm6, %xmm4			# alpha * sum
	movsd	(%r14,%r11,8), %xmm5		# old w[i]
	addsd	%xmm4, %xmm5			# w[i] + alpha*sum
	movsd	%xmm5, (%r14,%r11,8)		# store back

	incq	%r11
	jmp	.Lpart4_outer

.Lend:
	# Epilogue
	addq	$16, %rsp
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

	.size gemver, .-gemver
