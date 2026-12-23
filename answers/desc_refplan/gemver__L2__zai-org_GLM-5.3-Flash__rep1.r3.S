# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Computes, in order:
#   1. A = A + u1*v1^T + u2*v2^T
#   2. x = x + beta * A^T y + z      (uses the updated A)
#   3. w = w + alpha * A x           (uses the updated x)
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX (256-bit); no calls, no AVX-512.

	.text
	.globl gemver
	.p2align 4
gemver:
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Stack arguments (after return address and 5 saved regs):
	#   w at 48(%rsp), x at 56(%rsp), y at 64(%rsp), z at 72(%rsp)
	movq 48(%rsp), %r10		# r10 = w
	movq 56(%rsp), %r11		# r11 = x
	movq 64(%rsp), %rbx		# rbx = y
	movq 72(%rsp), %r12		# r12 = z

	movq %rdi, %r15
	andq $-4, %r15			# r15 = 4*(n/4), vector loop bound (in doubles)

	# -----------------------------------------------------------------
	# Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	# r13 -> current row of A, r14 = row index i, rax = column index j,
	# rdi = n is the bound.
	# -----------------------------------------------------------------
	xorl %r14d, %r14d
	movq %rsi, %r13
.Ls1_row:
	vbroadcastsd (%rdx,%r14,8), %ymm2	# u1[i]
	vbroadcastsd (%r8,%r14,8), %ymm3	# u2[i]
	xorl %eax, %eax
	cmpq %r15, %rax
	jae .Ls1_tail
.Ls1_vec:
	vmovupd (%r13,%rax,8), %ymm4		# A[i][j..j+3]
	vmovupd (%rcx,%rax,8), %ymm5		# v1[j..j+3]
	vmovupd (%r9,%rax,8), %ymm6		# v2[j..j+3]
	vmulpd %ymm2, %ymm5, %ymm5		# u1[i]*v1[j]
	vaddpd %ymm5, %ymm4, %ymm4
	vmulpd %ymm3, %ymm6, %ymm6		# u2[i]*v2[j]
	vaddpd %ymm6, %ymm4, %ymm4
	vmovupd %ymm4, (%r13,%rax,8)
	addq $4, %rax
	cmpq %r15, %rax
	jb .Ls1_vec
.Ls1_tail:
	cmpq %rdi, %rax
	jae .Ls1_next
	vmovsd (%r13,%rax,8), %xmm4
	vmovsd (%rcx,%rax,8), %xmm5
	vmulsd %xmm2, %xmm5, %xmm5
	vaddsd %xmm5, %xmm4, %xmm4
	vmovsd (%r9,%rax,8), %xmm5
	vmulsd %xmm3, %xmm5, %xmm5
	vaddsd %xmm5, %xmm4, %xmm4
	vmovsd %xmm4, (%r13,%rax,8)
	incq %rax
	jmp .Ls1_tail
.Ls1_next:
	leaq (%r13,%rdi,8), %r13		# advance row pointer by 8*n bytes
	incq %r14
	cmpq %rdi, %r14
	jb .Ls1_row

	# -----------------------------------------------------------------
	# Step 2: x[c] += beta * A^T y, done row by row:
	#   for each row r: x[c] += (beta*y[r]) * A[r][c]
	# -----------------------------------------------------------------
	vbroadcastsd %xmm1, %ymm3		# beta broadcast to all lanes
	xorl %r14d, %r14d
	movq %rsi, %r13
.Ls2_row:
	vbroadcastsd (%rbx,%r14,8), %ymm2	# y[r]
	vmulpd %ymm3, %ymm2, %ymm2		# t = beta*y[r]
	xorl %eax, %eax
	cmpq %r15, %rax
	jae .Ls2_tail
.Ls2_vec:
	vmovupd (%r11,%rax,8), %ymm4		# x[c..c+3]
	vmovupd (%r13,%rax,8), %ymm5		# A[r][c..c+3]
	vmulpd %ymm2, %ymm5, %ymm5
	vaddpd %ymm5, %ymm4, %ymm4
	vmovupd %ymm4, (%r11,%rax,8)
	addq $4, %rax
	cmpq %r15, %rax
	jb .Ls2_vec
.Ls2_tail:
	cmpq %rdi, %rax
	jae .Ls2_next
	vmovsd (%r13,%rax,8), %xmm5
	vmulsd %xmm2, %xmm5, %xmm5
	vaddsd (%r11,%rax,8), %xmm5, %xmm5
	vmovsd %xmm5, (%r11,%rax,8)
	incq %rax
	jmp .Ls2_tail
.Ls2_next:
	leaq (%r13,%rdi,8), %r13		# advance row pointer by 8*n bytes
	incq %r14
	cmpq %rdi, %r14
	jb .Ls2_row

	# -----------------------------------------------------------------
	# Step 3: x[c] += z[c]
	# -----------------------------------------------------------------
	xorl %eax, %eax
	cmpq %r15, %rax
	jae .Ls3_tail
.Ls3_vec:
	vmovupd (%r11,%rax,8), %ymm4
	vaddpd (%r12,%rax,8), %ymm4, %ymm4
	vmovupd %ymm4, (%r11,%rax,8)
	addq $4, %rax
	cmpq %r15, %rax
	jb .Ls3_vec
.Ls3_tail:
	cmpq %rdi, %rax
	jae .Ls3_done
	vmovsd (%r12,%rax,8), %xmm4
	vaddsd (%r11,%rax,8), %xmm4, %xmm4
	vmovsd %xmm4, (%r11,%rax,8)
	incq %rax
	jmp .Ls3_tail
.Ls3_done:

	# -----------------------------------------------------------------
	# Step 4: w[i] += alpha * (A row i . x), with the final x
	# -----------------------------------------------------------------
	xorl %r14d, %r14d
	movq %rsi, %r13
.Ls4_row:
	vxorpd %ymm6, %ymm6, %ymm6		# 4-lane accumulator
	xorl %eax, %eax
	cmpq %r15, %rax
	jae .Ls4_tail
.Ls4_vec:
	vmovupd (%r13,%rax,8), %ymm4		# A[i][c..c+3]
	vmovupd (%r11,%rax,8), %ymm5		# x[c..c+3]
	vmulpd %ymm5, %ymm4, %ymm4
	vaddpd %ymm4, %ymm6, %ymm6
	addq $4, %rax
	cmpq %r15, %rax
	jb .Ls4_vec
.Ls4_tail:
	cmpq %rdi, %rax
	jae .Ls4_reduce
	vmovsd (%r13,%rax,8), %xmm4
	vmovsd (%r11,%rax,8), %xmm5
	vmulsd %xmm5, %xmm4, %xmm4
	vaddsd %xmm4, %xmm6, %xmm6
	incq %rax
	jmp .Ls4_tail
.Ls4_reduce:
	# Horizontal reduction of the 4 lanes (done exactly once per row,
	# after all vector and scalar-tail contributions are accumulated).
	vextractf128 $1, %ymm6, %xmm7
	vaddpd %xmm7, %xmm6, %xmm6		# [a0+a2, a1+a3]
	vunpckhpd %xmm6, %xmm6, %xmm7		# [a1+a3, a1+a3]
	vaddsd %xmm7, %xmm6, %xmm6		# full dot product
.Ls4_endrow:
	vmulsd %xmm0, %xmm6, %xmm6		# alpha * dot
	vaddsd (%r10,%r14,8), %xmm6, %xmm6	# w[i] + alpha*dot
	vmovsd %xmm6, (%r10,%r14,8)
	leaq (%r13,%rdi,8), %r13		# advance row pointer by 8*n bytes
	incq %r14
	cmpq %rdi, %r14
	jb .Ls4_row

	vzeroupper
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size gemver, .-gemver
	.type gemver, @function
