# gemver: x86-64 GNU assembler, AT&T syntax, System V ABI.
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)

	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	# After 5 pushes (40 bytes), stack args are at rsp+8+40: w at 48(%rsp),
	# x at 56(%rsp), y at 64(%rsp), z at 72(%rsp).

	# r15 = n & -4  (vector loop bound, element count multiple of 4)
	movq	%rdi, %r15
	andq	$-4, %r15

	# r10 = 8*n (row stride in bytes); w pointer loaded later
	movq	%rdi, %r10
	shlq	$3, %r10

	# ----------------------------------------------------------------
	# Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	#   rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
	#   r13 = current row of A, r14 = row index, rax = column index
	# ----------------------------------------------------------------
	movq	%rsi, %r13
	xorl	%r14d, %r14d
.L1_row:
	vbroadcastsd	(%rdx,%r14,8), %ymm2	# u1[i]
	vbroadcastsd	(%r8,%r14,8), %ymm3	# u2[i]
	xorl	%eax, %eax
.L1_vec:
	cmpq	%r15, %rax
	jae	.L1_tail
	vmovupd	(%r13,%rax,8), %ymm4		# A[i][j..j+3]
	vmovupd	(%rcx,%rax,8), %ymm5		# v1[j..j+3]
	vmulpd	%ymm5, %ymm2, %ymm5
	vmovupd	(%r9,%rax,8), %ymm6		# v2[j..j+3]
	vmulpd	%ymm6, %ymm3, %ymm6
	vaddpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm6, %ymm4, %ymm4
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L1_vec
.L1_tail:
	cmpq	%rdi, %rax
	jae	.L1_next
	vmovsd	(%rdx,%r14,8), %xmm2		# u1[i]
	vmovsd	(%r8,%r14,8), %xmm3		# u2[i]
	vmovsd	(%rcx,%rax,8), %xmm4		# v1[j]
	vmulsd	%xmm4, %xmm2, %xmm4
	vmovsd	(%r9,%rax,8), %xmm5		# v2[j]
	vmulsd	%xmm5, %xmm3, %xmm5
	vmovsd	(%r13,%rax,8), %xmm6
	vaddsd	%xmm4, %xmm6, %xmm6
	vaddsd	%xmm5, %xmm6, %xmm6
	vmovsd	%xmm6, (%r13,%rax,8)
	incq	%rax
	jmp	.L1_tail
.L1_next:
	addq	%r10, %r13
	incq	%r14
	cmpq	%rdi, %r14
	jb	.L1_row

	# ----------------------------------------------------------------
	# Load output/input pointers from stack.
	# r10 = w, r11 = x, rbx = y, r12 = z.
	# r9 = 8*n row stride (v2 no longer needed).
	# ----------------------------------------------------------------
	movq	48(%rsp), %r10			# w
	movq	56(%rsp), %r11			# x
	movq	64(%rsp), %rbx			# y
	movq	72(%rsp), %r12			# z
	movq	%rdi, %r9
	shlq	$3, %r9

	# ----------------------------------------------------------------
	# Step 2: x[c] += beta * sum_j A[j][c] * y[j]
	#   AXPY form: for each row j, t = beta*y[j];
	#   x[c] += t * A[j][c] for all c.
	#   r13 = current row of A (restart from A[0][0]), r14 = row index j
	# ----------------------------------------------------------------
	movq	%rsi, %r13			# reset row pointer to A
	xorl	%r14d, %r14d
.L2_row:
	vmovsd	(%rbx,%r14,8), %xmm2		# y[j]
	vmulsd	%xmm1, %xmm2, %xmm2		# t = beta * y[j]
	vbroadcastsd	%xmm2, %ymm2
	xorl	%eax, %eax
.L2_vec:
	cmpq	%r15, %rax
	jae	.L2_tail
	vmovupd	(%r13,%rax,8), %ymm4		# A[j][c..c+3]
	vmovupd	(%r11,%rax,8), %ymm6		# x[c..c+3]
	vmulpd	%ymm4, %ymm2, %ymm5
	vaddpd	%ymm5, %ymm6, %ymm6
	vmovupd	%ymm6, (%r11,%rax,8)
	addq	$4, %rax
	jmp	.L2_vec
.L2_tail:
	cmpq	%rdi, %rax
	jae	.L2_next
	vmovsd	(%r13,%rax,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vmovsd	(%r11,%rax,8), %xmm4
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%r11,%rax,8)
	incq	%rax
	jmp	.L2_tail
.L2_next:
	addq	%r9, %r13
	incq	%r14
	cmpq	%rdi, %r14
	jb	.L2_row

	# ----------------------------------------------------------------
	# Step 3: x[c] += z[c]
	# ----------------------------------------------------------------
	xorl	%eax, %eax
.L3_vec:
	cmpq	%r15, %rax
	jae	.L3_tail
	vmovupd	(%r11,%rax,8), %ymm4
	vmovupd	(%r12,%rax,8), %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r11,%rax,8)
	addq	$4, %rax
	jmp	.L3_vec
.L3_tail:
	cmpq	%rdi, %rax
	jae	.L3_done
	vmovsd	(%r11,%rax,8), %xmm4
	vmovsd	(%r12,%rax,8), %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r11,%rax,8)
	incq	%rax
	jmp	.L3_tail
.L3_done:

	# ----------------------------------------------------------------
	# Step 4: w[i] += alpha * sum_j A[i][j] * x[j]
	#   r13 = current row of A (restart from A[0][0]), r14 = row index i
	#   ymm2 = 4-lane vector accumulator, xmm3 = scalar-tail accumulator
	# ----------------------------------------------------------------
	movq	%rsi, %r13
	xorl	%r14d, %r14d
.L4_row:
	vxorpd	%ymm2, %ymm2, %ymm2		# zero vector accumulator
	vxorpd	%xmm3, %xmm3, %xmm3		# zero scalar-tail accumulator
	xorl	%eax, %eax
.L4_vec:
	cmpq	%r15, %rax
	jae	.L4_tail
	vmovupd	(%r13,%rax,8), %ymm4		# A[i][c..c+3]
	vmovupd	(%r11,%rax,8), %ymm5		# x[c..c+3]
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	addq	$4, %rax
	jmp	.L4_vec
.L4_tail:
	cmpq	%rdi, %rax
	jae	.L4_reduce
	vmovsd	(%r13,%rax,8), %xmm4
	vmovsd	(%r11,%rax,8), %xmm5
	vmulsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	incq	%rax
	jmp	.L4_tail
.L4_reduce:
	# reduce the 4-lane vector accumulator to a scalar (all xmm operands)
	vextractf128	$1, %ymm2, %xmm4	# xmm4 = high two lanes
	vaddpd	%xmm2, %xmm4, %xmm4		# xmm4[0] = lane sum, xmm4[1] = extra
	vhaddpd	%xmm4, %xmm4, %xmm4		# xmm4[0] = total vector sum
	vaddsd	%xmm3, %xmm4, %xmm4		# add scalar-tail sum
	vmulsd	%xmm0, %xmm4, %xmm4		# alpha * d
	vmovsd	(%r10,%r14,8), %xmm5		# w[i]
	vaddsd	%xmm4, %xmm5, %xmm5
	vmovsd	%xmm5, (%r10,%r14,8)
	addq	%r9, %r13
	incq	%r14
	cmpq	%rdi, %r14
	jb	.L4_row

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	vzeroupper
	ret
	.size	gemver, .-gemver
