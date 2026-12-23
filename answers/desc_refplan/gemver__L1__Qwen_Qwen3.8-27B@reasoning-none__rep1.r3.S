	.text
	.globl gemver
	.type gemver, @function

gemver:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$32, %rsp

	# Entry: rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2, xmm0=alpha, xmm1=beta
	# Stack args: w, x, y, z at 8(%rsp), 16(%rsp), 24(%rsp), 32(%rsp)
	# After 5 pushes (40 bytes): w at 48(%rsp), x at 56(%rsp), y at 64(%rsp), z at 72(%rsp)
	# After subq $32: w at 80(%rsp), x at 88(%rsp), y at 96(%rsp), z at 104(%rsp)

	movq	80(%rsp), %r10		# w
	movq	88(%rsp), %r11		# x
	movq	96(%rsp), %rbx		# y
	movq	104(%rsp), %r12		# z
	movq	%rdi, %r13			# n

	# Save alpha and beta on stack (since we use xmm0/xmm1 for other purposes)
	movsd	%xmm0, 112(%rsp)		# alpha
	movsd	%xmm1, 120(%rsp)		# beta

	# rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
	# r13 = n

	movq	%r13, %r15
	andq	$-4, %r15			# r15 = n & ~3

	# Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	movq	$0, %r14			# r14 = row index i
.Ls1_i:
	cmpq	%r13, %r14
	je	.Ls1_done
	# Compute row pointer: &A[i][0] = A + i*n*8
	movq	%r14, %rax
	imulq	%r13, %rax
	leaq	(%rsi,%rax,8), %rax		# rax = row_ptr

	# Load u1[i] and u2[i], broadcast
	movsd	(%rdx,%r14,8), %xmm4
	movsd	(%r8,%r14,8), %xmm5
	vbroadcastsd %xmm4, %ymm2		# ymm2 = u1[i]
	vbroadcastsd %xmm5, %ymm3		# ymm3 = u2[i]

	# Vector part of row update
	movq	$0, %r11
	movq	%r15, %r12			# r12 = n&~3 (temp, overwriting z pointer? No, r12=z. Let me use a local)
	# Actually, let me use a different approach. Save n&~3 once.
	# I'll compute n&~3 and keep it in r15 throughout, using r12 as scratch for column loop end.
	movq	%r13, %r12
	andq	$-4, %r12			# r12 = n & ~3
.Ls1_j_vec:
	cmpq	%r12, %r11
	jge	.Ls1_j_vec_done
	vmovupd	(%rax,%r11,8), %ymm4		# A[i][j..j+3]
	vmovupd	(%rcx,%r11,8), %ymm5		# v1[j..j+3]
	vmovupd	(%r9,%r11,8), %ymm6		# v2[j..j+3]
	vmulpd	%ymm2, %ymm5, %ymm5		# u1[i]*v1[j..]
	vmulpd	%ymm3, %ymm6, %ymm6		# u2[i]*v2[j..]
	vaddpd	%ymm4, %ymm5, %ymm5		# A + u1*v1
	vaddpd	%ymm5, %ymm6, %ymm6		# + u2*v2
	vmovupd	%ymm6, (%rax,%r11,8)		# store back
	addq	$4, %r11
	jmp	.Ls1_j_vec
.Ls1_j_vec_done:
	# Scalar tail
	movq	%r13, %r12
	cmpq	%r13, %r11
	je	.Ls1_next_row
.Ls1_j_scalar:
	cmpq	%r13, %r11
	jge	.Ls1_next_row
	movsd	(%rax,%r11,8), %xmm4
	movsd	(%rcx,%r11,8), %xmm5
	mulsd	%xmm4, %xmm5				# Wait, xmm4 was A[i][j], xmm5 = v1[j]
	# Actually: A[i][j] is in xmm4, v1[j] in xmm5
	# We want: A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
	# u1[i] is in ymm2 (lower 64 bits), u2[i] in ymm3 (lower 64 bits)
	movsd	(%r9,%r11,8), %xmm6
	mulsd	%xmm2, %xmm5				# u1[i]*v1[j]  -- but xmm2 holds u1[i] broadcast, lower 64 is u1[i]
	mulsd	%xmm3, %xmm6				# u2[i]*v2[j]
	addsd	%xmm4, %xmm5				# A + u1*v1
	addsd	%xmm6, %xmm5				# + u2*v2
	movsd	%xmm5, (%rax,%r11,8)
	addq	$1, %r11
	jmp	.Ls1_j_scalar
.Ls1_next_row:
	addq	$1, %r14
	jmp	.Ls1_i
.Ls1_done:
	# Step 2: x[j] += beta * sum_i A[i][j] * y[i]
	# For each row i: x[j] += beta * y[i] * A[i][j] for all j
	movq	$0, %r14			# r14 = row index i
.Ls2_i:
	cmpq	%r13, %r14
	je	.Ls2_done
	# row_ptr
	movq	%r14, %rax
	imulq	%r13, %rax
	leaq	(%rsi,%rax,8), %rax		# rax = row_ptr

	# Load y[i], multiply by beta, broadcast
	movsd	(%rbx,%r14,8), %xmm4
	movsd	120(%rsp), %xmm5			# beta
	vmulsd	%xmm4, %xmm5, %xmm5
	vbroadcastsd %xmm5, %ymm2		# ymm2 = beta * y[i]

	# Vector part
	movq	$0, %r11
	movq	%r13, %r12
	andq	$-4, %r12			# r12 = n & ~3
.Ls2_j_vec:
	cmpq	%r12, %r11
	jge	.Ls2_j_vec_done
	vmovupd	(%rax,%r11,8), %ymm3		# A[i][j..]
	vmovupd	(%r10,%r11,8), %ymm4		# x[j..]
	vmulpd	%ymm3, %ymm2, %ymm5		# A * (beta*y[i])
	vaddpd	%ymm4, %ymm5, %ymm5		# x + A*(beta*y[i])
	vmovupd	%ymm5, (%r10,%r11,8)		# store x
	addq	$4, %r11
	jmp	.Ls2_j_vec
.Ls2_j_vec_done:
	# Scalar tail
	movq	%r13, %r12
	cmpq	%r13, %r11
	je	.Ls2_next_row
.Ls2_j_scalar:
	cmpq	%r13, %r11
	jge	.Ls2_next_row
	movsd	(%rax,%r11,8), %xmm3
	mulsd	%xmm5, %xmm3				# (beta*y[i]) * A[i][j]
	addsd	%xmm3, (%r10,%r11,8)
	addq	$1, %r11
	jmp	.Ls2_j_scalar
.Ls2_next_row:
	addq	$1, %r14
	jmp	.Ls2_i
.Ls2_done:
	# Step 3: x[i] += z[i]
	movq	$0, %r11
	movq	%r13, %r12
	andq	$-4, %r12			# r12 = n & ~3
.Ls3_j_vec:
	cmpq	%r12, %r11
	jge	.Ls3_j_vec_done
	vmovupd	(%r10,%r11,8), %ymm4
	vaddpd	(%r12,%r11,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%r10,%r11,8)
	addq	$4, %r11
	jmp	.Ls3_j_vec
.Ls3_j_vec_done:
	# Scalar tail
	movq	%r13, %r12
	cmpq	%r13, %r11
	je	.Ls3_done
.Ls3_j_scalar:
	cmpq	%r13, %r11
	jge	.Ls3_done
	movsd	(%r10,%r11,8), %xmm4
	addsd	(%r12,%r11,8), %xmm4
	movsd	%xmm4, (%r10,%r11,8)
	addq	$1, %r11
	jmp	.Ls3_j_scalar
.Ls3_done:
	# Step 4: w[i] += alpha * sum_j A[i][j] * x[j]
	movq	$0, %r14			# r14 = row index i
.Ls4_i:
	cmpq	%r13, %r14
	je	.Ls4_done
	# row_ptr
	movq	%r14, %rax
	imulq	%r13, %rax
	leaq	(%rsi,%rax,8), %rax		# rax = row_ptr

	# Dot product: sum_j A[i][j] * x[j]
	vxorps	%ymm4, %ymm4, %ymm4
	vxorps	%ymm5, %ymm5, %ymm5
	movq	$0, %r11
	movq	%r13, %r12
	andq	$-4, %r12			# r12 = n & ~3
.Ls4_j_vec:
	cmpq	%r12, %r11
	jge	.Ls4_j_vec_done
	vmovupd	(%rax,%r11,8), %ymm6		# A[i][j..]
	vmovupd	(%r10,%r11,8), %ymm7		# x[j..]
	vmulpd	%ymm6, %ymm7, %ymm7		# A*x
	vaddpd	%ymm7, %ymm4, %ymm4
	vaddpd	%ymm7, %ymm5, %ymm5
	addq	$4, %r11
	jmp	.Ls4_j_vec
.Ls4_j_vec_done:
	# Reduce: sum the 8 doubles in ymm4 and ymm5
	# ymm4 has 4 partial sums, ymm5 has 4 partial sums
	# First sum ymm4 and ymm5 into one ymm
	vaddpd	%ymm4, %ymm5, %ymm5
	# Now ymm5 has 4 partial sums
	# Use vextractf128 to get upper 128 bits
	vextractf128 $1, %ymm5, %xmm6
	vaddpd	%xmm5, %xmm6, %xmm5
	# Now xmm5 has 4 partial sums
	# Use vhaddpd to sum pairs
	vhaddpd	%xmm5, %xmm5, %xmm5
	# Now xmm5 has 2 partial sums: [s0+s2, s1+s3, s0+s2, s1+s3]
	# Sum the last two
	vaddsd	%xmm1, %xmm0, %xmm0
	# Now xmm0 has the total sum

	# Scalar tail
	movq	%r13, %r12
	cmpq	%r13, %r11
	je	.Ls4_w
.Ls4_j_scalar:
	cmpq	%r13, %r11
	jge	.Ls4_w
	movsd	(%rax,%r11,8), %xmm1
	mulsd	(%r10,%r11,8), %xmm1
	addsd	%xmm1, %xmm0
	addq	$1, %r11
	jmp	.Ls4_j_scalar
.Ls4_w:
	# w[i] += alpha * dot
	movsd	112(%rsp), %xmm1			# alpha
	mulsd	%xmm0, %xmm1
	addsd	%xmm1, (%r10,%r14,8)
	addq	$1, %r14
	jmp	.Ls4_i
.Ls4_done:
	vzeroupper
	addq	$32, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size gemver, .-gemver
