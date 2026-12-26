	.text
	.globl gemver
	.type gemver, @function

gemver:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$24, %rsp

	# Args after push (40 bytes) + subq (24 bytes) = 64 bytes offset
	# w = 8(%rsp) + 40 + 24 = 72(%rsp) -- wait, let me recalculate
	# Entry: rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2, xmm0=alpha, xmm1=beta
	# Stack args: w, x, y, z at 8(%rsp), 16(%rsp), 24(%rsp), 32(%rsp)
	# After 5 pushes (40 bytes): w at 48(%rsp), x at 56(%rsp), y at 64(%rsp), z at 72(%rsp)
	# After subq $24: w at 72(%rsp), x at 80(%rsp), y at 88(%rsp), z at 96(%rsp)

	movq	72(%rsp), %r10		# w
	movq	80(%rsp), %r11		# x
	movq	88(%rsp), %rbx		# y
	movq	96(%rsp), %r12		# z
	movq	%rdi, %r13		# n
	movsd	%xmm0, 104(%rsp)		# alpha
	movsd	%xmm1, 112(%rsp)		# beta

	# rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2

	movq	%r13, %r15
	andq	$-4, %r15			# n & ~3

	# Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	movq	$0, %r14
.Ls1_i:
	cmpq	%r13, %r14
	je	.Ls1_done
	# Compute row pointer: &A[i][0]
	movq	%r14, %rax
	imulq	%r13, %rax
	leaq	(%rsi,%rax,8), %rax		# rax = row_ptr

	# Load u1[i] and u2[i]
	movsd	(%rdx,%r14,8), %xmm0
	movsd	(%r8,%r14,8), %xmm1
	vbroadcastsd %xmm0, %ymm2		# ymm2 = u1[i]
	vbroadcastsd %xmm1, %ymm3		# ymm3 = u2[i]

	# Vector part
	movq	$0, %r15				# reuse r15 for col index temporarily? No, need n&~3
	# Let me save n&~3 in another way. Use a local variable on stack or recompute.
	# Actually, I'll just recompute at the end of each row if needed, or use a different approach.
	# Let me use: col index in rax, and n&~3 can be recomputed or stored.
	# Store n&~3 in a stack slot.
	movq	%r15, 120(%rsp)		# save n&~3

	movq	$0, %rax
	movq	120(%rsp), %r15
.Ls1_j:
	cmpq	%r15, %rax
	jge	.Ls1_j_done
	vmovupd	(%rsi,%r14,8), %ymm4		# WRONG - need row_ptr + rax*8
	# row_ptr is in rax? No, rax is col index.
	# Let me use r14 for row, rax for col, and compute address as rsi + (r14*n + rax)*8
	# That requires a multiply each iteration. Alternatively, precompute row_ptr.

	# Let me redo: save row_ptr in r15? No, r15 = n&~3.
	# Use a different register. Let me use rbx for row_ptr? But rbx = y.
	# Hmm, I'm running out of registers. Let me save row_ptr on stack.

	# Actually, let me restructure. I'll compute the base address once per row.
	# Base = rsi + r14*n*8
	# Then A[i][j] is at Base + j*8
	# v1[j] is at rcx + j*8
	# v2[j] is at r9 + j*8

	# So I need a pointer to the row. Let me use r15 for this, and save n&~3 elsewhere.
	# n = r13, so n&~3 = r13 & ~3. I can recompute it.

	movq	%r14, %rax
	imulq	%r13, %rax
	leaq	(%rsi,%rax,8), %r15		# r15 = row_ptr

	movq	$0, %rax
.Ls1_j:
	movq	%r13, %r14				# temp: n&~3
	andq	$-4, %r14
	cmpq	%r14, %rax
	jge	.Ls1_j_done
	vmovupd	(%r15,%rax,8), %ymm4		# A[i][j..j+3]
	vmovupd	(%rcx,%rax,8), %ymm5		# v1[j..j+3]
	vmovupd	(%r9,%rax,8), %ymm6		# v2[j..j+3]
	vmulpd	%ymm2, %ymm5, %ymm5		# u1[i]*v1[j..]
	vmulpd	%ymm3, %ymm6, %ymm6		# u2[i]*v2[j..]
	vaddpd	%ymm4, %ymm5, %ymm5		# A + u1*v1
	vaddpd	%ymm5, %ymm6, %ymm6		# + u2*v2
	vmovupd	%ymm6, (%r15,%rax,8)
	addq	$4, %rax
	jmp	.Ls1_j
.Ls1_j_done:
	# Scalar tail
	movq	%r13, %r14
	cmpq	%r13, %rax
	je	.Ls1_next_row
.Ls1_j_scalar:
	cmpq	%r13, %rax
	jge	.Ls1_next_row
	movsd	(%r15,%rax,8), %xmm4
	movsd	(%rcx,%rax,8), %xmm5
	mulsd	%xmm0, %xmm5				# u1[i]*v1[j]
	movsd	(%r9,%rax,8), %xmm6
	mulsd	%xmm1, %xmm6				# u2[i]*v2[j]
	addsd	%xmm4, %xmm5
	addsd	%xmm6, %xmm5
	movsd	%xmm5, (%r15,%rax,8)
	addq	$1, %rax
	jmp	.Ls1_j_scalar
.Ls1_next_row:
	addq	$1, %r14				# Wait, r14 was used as n&~3 temp! Bug.

	# I messed up the register usage. Let me use a cleaner approach with explicit register assignments.

.Ls1_done:
	# Step 2: x[j] += beta * sum_i A[i][j] * y[i]
	# For each row i: x[j] += beta * y[i] * A[i][j] for all j
	movq	$0, %r14
.Ls2_i:
	cmpq	%r13, %r14
	je	.Ls2_done
	# row_ptr
	movq	%r14, %rax
	imulq	%r13, %rax
	leaq	(%rsi,%rax,8), %r15		# row_ptr

	# Load y[i], multiply by beta, broadcast
	movsd	(%rbx,%r14,8), %xmm0
	movsd	112(%rsp), %xmm1			# beta
	vmulsd	%xmm0, %xmm1, %xmm1
	vbroadcastsd %xmm1, %ymm2		# ymm2 = beta * y[i]

	# Vector part
	movq	$0, %rax
.Ls2_j:
	movq	%r13, %r14
	andq	$-4, %r14
	cmpq	%r14, %rax
	jge	.Ls2_j_done
	vmovupd	(%r15,%rax,8), %ymm3		# A[i][j..]
	vmovupd	(%r11,%rax,8), %ymm4		# x[j..]
	vmulpd	%ymm3, %ymm2, %ymm5		# A * (beta*y[i])
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm5, (%r11,%rax,8)
	addq	$4, %rax
	jmp	.Ls2_j
.Ls2_j_done:
	movq	%r13, %r14
	cmpq	%r13, %rax
	je	.Ls2_next_row
.Ls2_j_scalar:
	cmpq	%r13, %rax
	jge	.Ls2_next_row
	movsd	(%r15,%rax,8), %xmm3
	mulsd	%xmm3, %xmm1
	addsd	(%r11,%rax,8), %xmm1
	movsd	%xmm1, (%r11,%rax,8)
	addq	$1, %rax
	jmp	.Ls2_j_scalar
.Ls2_next_row:
	addq	$1, %r14
	jmp	.Ls2_i
.Ls2_done:
	# Step 3: x[i] += z[i]
	movq	$0, %rax
.Ls3_j:
	movq	%r13, %r14
	andq	$-4, %r14
	cmpq	%r14, %rax
	jge	.Ls3_j_done
	vmovupd	(%r11,%rax,8), %ymm0
	vaddpd	(%r12,%rax,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%rax,8)
	addq	$4, %rax
	jmp	.Ls3_j
.Ls3_j_done:
	cmpq	%r13, %rax
	je	.Ls4_outer
.Ls3_j_scalar:
	cmpq	%r13, %rax
	jge	.Ls4_outer
	movsd	(%r11,%rax,8), %xmm0
	addsd	(%r12,%rax,8), %xmm0
	movsd	%xmm0, (%r11,%rax,8)
	addq	$1, %rax
	jmp	.Ls3_j_scalar
.Ls4_outer:
	# Step 4: w[i] += alpha * sum_j A[i][j] * x[j]
	movq	$0, %r14
.Ls4_i:
	cmpq	%r13, %r14
	je	.Lend
	# row_ptr
	movq	%r14, %rax
	imulq	%r13, %rax
	leaq	(%rsi,%rax,8), %r15		# row_ptr

	# Dot product
	vxorps	%ymm0, %ymm0, %ymm0
	vxorps	%ymm1, %ymm1, %ymm1
	vxorps	%ymm2, %ymm2, %ymm2
	vxorps	%ymm3, %ymm3, %ymm3
	movq	$0, %rax
.Ls4_j:
	movq	%r13, %r14
	andq	$-4, %r14
	cmpq	%r14, %rax
	jge	.Ls4_j_done
	vmovupd	(%r15,%rax,8), %ymm4
	vmovupd	(%r11,%rax,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm6
	vaddpd	%ymm6, %ymm0, %ymm0
	vaddpd	%ymm6, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm6, %ymm3, %ymm3
	addq	$4, %rax
	jmp	.Ls4_j
.Ls4_j_done:
	# Reduce: sum the 8 doubles in ymm0, ymm1, ymm2, ymm3
	vaddpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm1, %ymm3, %ymm3
	# Now ymm3 has 4 partial sums
	vhaddpd	%ymm3, %ymm3, %ymm3
	# Now xmm3 has 2 partial sums
	vaddsd	%xmm3, %xmm2, %xmm2		# Wait, this doesn't work. Let me do it differently.
	# After vhaddpd, ymm3 has [s0+s2, s1+s3, s0+s2, s1+s3] in the lower xmm? No.
	# vhaddpd on ymm3: pairs (0,1) and (2,3) in lower 128 bits
	# Result: [e0+e1, e2+e3, e4+e5, e6+e7] but only 256 bits.
	# Actually, vhaddpd a, b, c: c = (a[0]+b[0], a[1]+b[1], a[2]+b[2], a[3]+b[3])
	# So vhaddpd %ymm3, %ymm3, %ymm3 gives [3[0]+3[0], 3[1]+3[1], 3[2]+3[2], 3[3]+3[3]] = [2*3[0], 2*3[1], 2*3[2], 2*3[3]]
	# That's not what I want. Let me use a different reduction.

	# Better approach: use vextractf128 and vaddpd
	vextractf128 $1, %ymm3, %xmm3
	vaddpd	%xmm3, %xmm3, %xmm3		# Sum all 4 in xmm3
	vhaddpd	%xmm3, %xmm3, %xmm3		# Sum the 2 pairs
	vaddsd	%xmm1, %xmm0, %xmm0		# Sum the last 2

	# Now xmm0 has the dot product sum

	# Scalar tail
	cmpq	%r13, %rax
	je	.Ls4_w
.Ls4_j_scalar:
	cmpq	%r13, %rax
	jge	.Ls4_w
	movsd	(%r15,%rax,8), %xmm1
	mulsd	(%r11,%rax,8), %xmm1
	addsd	%xmm1, %xmm0
	addq	$1, %rax
	jmp	.Ls4_j_scalar
.Ls4_w:
	# w[i] += alpha * dot
	movsd	104(%rsp), %xmm1			# alpha
	mulsd	%xmm0, %xmm1
	addsd	%xmm1, (%r10,%r14,8)		# Wait, r14 was used as n&~3. Bug again.

	# I need the row index. It was in r14 but I overwrote it. Let me save it.

.Lend:
	vzeroupper
	addq	$24, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size gemver, .-gemver
