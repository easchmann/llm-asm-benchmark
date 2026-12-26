	.text
	.globl	gemver
	.type	gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V ABI:
#   rdi = n,  xmm0 = alpha, xmm1 = beta
#   rsi = A,  rdx = u1, rcx = v1, r8 = u2, r9 = v2
#   on entry: w = 8(%rsp), x = 16(%rsp), y = 24(%rsp), z = 32(%rsp)
#
# After 5 pushes: w, x, y, z at 48/56/64/72(%rsp).
# Register use:
#   r10 = w, r11 = x, rbx = y, r12 = z
#   r13 = current row of A, r14 = row index, rax = column index
#   r15 = n & -4 (number of columns handled by 4-wide vector loop)
#   xmm0 = alpha (kept), xmm1 = beta (kept), ymm2-ymm7 temporaries

gemver:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	48(%rsp), %r10		# w
	movq	56(%rsp), %r11		# x
	movq	64(%rsp), %rbx		# y
	movq	72(%rsp), %r12		# z

	movq	%rdi, %r15
	andq	$-4, %r15		# r15 = n & -4

# ------------------------------------------------------------------
# Step 1: A = A + u1*v1^T + u2*v2^T
# ------------------------------------------------------------------
	movq	%rsi, %r13		# r13 = &A[0][0]
	xorq	%r14, %r14		# i = 0
.L1_outer:
	cmpq	%rdi, %r14
	jge	.L1_done
	vbroadcastsd (%rdx,%r14,8), %ymm2	# u1[i] in all lanes
	vbroadcastsd (%r8,%r14,8), %ymm3	# u2[i] in all lanes
	xorq	%rax, %rax		# j = 0
.L1_vec:
	cmpq	%r15, %rax
	jge	.L1_tail
	vmovupd	(%r13,%rax,8), %ymm4	# A[i][j..j+3]
	vmovupd	(%rcx,%rax,8), %ymm5	# v1[j..j+3]
	vmulpd	%ymm5, %ymm2, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4	# A + u1[i]*v1
	vmovupd	(%r9,%rax,8), %ymm6	# v2[j..j+3]
	vmulpd	%ymm6, %ymm3, %ymm6
	vaddpd	%ymm6, %ymm4, %ymm4	# + u2[i]*v2
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	cmpq	%r15, %rax
	jl	.L1_vec
.L1_tail:
	cmpq	%rdi, %rax
	jge	.L1_next
	vmovsd	(%r13,%rax,8), %xmm4
	vmovsd	(%rcx,%rax,8), %xmm5
	vmulsd	%xmm5, %xmm2, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	(%r9,%rax,8), %xmm6
	vmulsd	%xmm6, %xmm3, %xmm6
	vaddsd	%xmm6, %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	incq	%rax
	jmp	.L1_tail
.L1_next:
	leaq	(%r13,%rdi,8), %r13	# next row of A
	incq	%r14
	jmp	.L1_outer
.L1_done:

# ------------------------------------------------------------------
# Step 2: x = x + beta * A^T * y   (uses updated A)
# row r: x[c] += (beta*y[r]) * A[r][c] for all c
# ------------------------------------------------------------------
	vbroadcastsd %xmm1, %ymm7	# beta in all lanes (AVX2)
	movq	%rsi, %r13		# r13 = &A[0][0]
	xorq	%r14, %r14		# r = 0
.L2_outer:
	cmpq	%rdi, %r14
	jge	.L2_done
	vbroadcastsd (%rbx,%r14,8), %ymm2	# y[r] in all lanes
	vmulpd	%ymm2, %ymm7, %ymm2	# t = beta*y[r] (all lanes)
	xorq	%rax, %rax		# c = 0
.L2_vec:
	cmpq	%r15, %rax
	jge	.L2_tail
	vmovupd	(%r11,%rax,8), %ymm4	# x[c..c+3]
	vmovupd	(%r13,%rax,8), %ymm5	# A[r][c..c+3]
	vmulpd	%ymm5, %ymm2, %ymm6
	vaddpd	%ymm6, %ymm4, %ymm4
	vmovupd	%ymm4, (%r11,%rax,8)
	addq	$4, %rax
	cmpq	%r15, %rax
	jl	.L2_vec
.L2_tail:
	cmpq	%rdi, %rax
	jge	.L2_next
	vmovsd	(%r11,%rax,8), %xmm4
	vmovsd	(%r13,%rax,8), %xmm5
	vmulsd	%xmm5, %xmm2, %xmm6
	vaddsd	%xmm6, %xmm4, %xmm4
	vmovsd	%xmm4, (%r11,%rax,8)
	incq	%rax
	jmp	.L2_tail
.L2_next:
	leaq	(%r13,%rdi,8), %r13
	incq	%r14
	jmp	.L2_outer
.L2_done:

# ------------------------------------------------------------------
# Step 3: x = x + z
# ------------------------------------------------------------------
	xorq	%rax, %rax		# c = 0
.L3_vec:
	cmpq	%r15, %rax
	jge	.L3_tail
	vmovupd	(%r11,%rax,8), %ymm4
	vmovupd	(%r12,%rax,8), %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r11,%rax,8)
	addq	$4, %rax
	cmpq	%r15, %rax
	jl	.L3_vec
.L3_tail:
	cmpq	%rdi, %rax
	jge	.L3_done
	vmovsd	(%r11,%rax,8), %xmm4
	vmovsd	(%r12,%rax,8), %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r11,%rax,8)
	incq	%rax
	jmp	.L3_tail
.L3_done:

# ------------------------------------------------------------------
# Step 4: w = w + alpha * A * x   (uses updated A and x)
# row i: d = dot(A[i][:], x[:]);  w[i] += alpha*d
# ------------------------------------------------------------------
	movq	%rsi, %r13		# r13 = &A[0][0]
	xorq	%r14, %r14		# i = 0
.L4_outer:
	cmpq	%rdi, %r14
	jge	.L4_done
	vxorpd	%ymm4, %ymm4, %ymm4	# vector accumulator
	xorq	%rax, %rax		# j = 0
.L4_vec:
	cmpq	%r15, %rax
	jge	.L4_reduce
	vmovupd	(%r13,%rax,8), %ymm5	# A[i][j..j+3]
	vmovupd	(%r11,%rax,8), %ymm6	# x[j..j+3]
	vmulpd	%ymm6, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	addq	$4, %rax
	cmpq	%r15, %rax
	jl	.L4_vec
.L4_reduce:
	vextractf128 $1, %ymm4, %xmm5
	vaddpd	%xmm5, %xmm4, %xmm4	# lane sums: xmm4 = [a+c, b+d]
	vpermilpd $1, %xmm4, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4	# xmm4 = a+b+c+d
.L4_tail:
	cmpq	%rdi, %rax
	jge	.L4_store
	vmovsd	(%r13,%rax,8), %xmm5
	vmovsd	(%r11,%rax,8), %xmm6
	vmulsd	%xmm6, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	incq	%rax
	jmp	.L4_tail
.L4_store:
	vmovsd	(%r10,%r14,8), %xmm5
	vmulsd	%xmm4, %xmm0, %xmm6	# alpha*d
	vaddsd	%xmm6, %xmm5, %xmm5
	vmovsd	%xmm5, (%r10,%r14,8)
	leaq	(%r13,%rdi,8), %r13	# next row of A
	incq	%r14
	jmp	.L4_outer
.L4_done:

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	vzeroupper
	ret
	.size	gemver, .-gemver
	.section .note.GNU-stack,"",@progbits
