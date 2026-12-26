	.file	"gemver.S"
	.text
	.globl	gemver
	.type	gemver, @function

# void gemver(long n, double alpha, double beta,
#             double *A, const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V ABI:
#   rdi = n        xmm0 = alpha   xmm1 = beta
#   rsi = A        rdx = u1       rcx = v1       r8 = u2   r9 = v2
#   w, x, y, z on stack: 8/16/24/32(%rsp) at entry
#
# After pushing rbx, r12, r13, r14, r15 (40 bytes):
#   w = 48(%rsp), x = 56(%rsp), y = 64(%rsp), z = 72(%rsp)
#
# Register use inside:
#   r10 = w, r11 = x, rbx = y, r12 = z
#   r13 = current row pointer of A, r14 = row index
#   rax = column index, r15 = n & -4 (multiple-of-4 vector bound)
#   xmm0 = alpha, xmm1 = beta (preserved throughout)
#   ymm2-ymm5 = temporaries / broadcasts

gemver:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	48(%rsp), %r10			# r10 = w
	movq	56(%rsp), %r11			# r11 = x
	movq	64(%rsp), %rbx			# rbx = y
	movq	72(%rsp), %r12			# r12 = z

	movq	%rdi, %r15
	andq	$-4, %r15			# r15 = n & -4

# ----------------------------------------------------------------------
# Step 1: A = A + u1*v1^T + u2*v2^T   (row by row, in place)
# ----------------------------------------------------------------------
	movq	%rsi, %r13			# r13 = &A[0][0]
	xorl	%r14d, %r14d			# i = 0
.L1_row:
	vbroadcastsd (%rdx,%r14,8), %ymm2	# ymm2 = u1[i]
	vbroadcastsd (%r8,%r14,8), %ymm3	# ymm3 = u2[i]
	xorl	%eax, %eax			# j = 0
.L1_vec:
	cmpq	%rax, %r15
	jle	.L1_tail
	vmovupd	(%r13,%rax,8), %ymm4		# A[i][j..j+3]
	vmulpd	(%rcx,%rax,8), %ymm2, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4		# A + u1[i]*v1[j]
	vmulpd	(%r9,%rax,8), %ymm3, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4		# + u2[i]*v2[j]
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L1_vec
.L1_tail:
	cmpq	%rax, %rdi
	jle	.L1_next
	vmovsd	(%r13,%rax,8), %xmm4
	vmulsd	(%rcx,%rax,8), %xmm2, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmulsd	(%r9,%rax,8), %xmm3, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	incq	%rax
	jmp	.L1_tail
.L1_next:
	leaq	(%r13,%rdi,8), %r13		# advance to next row of A
	incq	%r14
	cmpq	%r14, %rdi
	jg	.L1_row

# ----------------------------------------------------------------------
# Step 2: x = x + beta * A^T * y   (uses the updated A)
#         for each row r: x[c] += (beta*y[r]) * A[r][c]
# ----------------------------------------------------------------------
	movq	%rsi, %r13			# reset row pointer
	xorl	%r14d, %r14d			# r = 0
.L2_row:
	vmovsd	(%rbx,%r14,8), %xmm4		# y[r]
	vmulsd	%xmm1, %xmm4, %xmm4		# t = beta * y[r]
	vbroadcastsd %xmm4, %ymm2		# broadcast t
	xorl	%eax, %eax			# c = 0
.L2_vec:
	cmpq	%rax, %r15
	jle	.L2_tail
	vmovupd	(%r11,%rax,8), %ymm3		# x[c..c+3]
	vmulpd	(%r13,%rax,8), %ymm2, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3		# x[c] += t * A[r][c]
	vmovupd	%ymm3, (%r11,%rax,8)
	addq	$4, %rax
	jmp	.L2_vec
.L2_tail:
	cmpq	%rax, %rdi
	jle	.L2_next
	vmovsd	(%r11,%rax,8), %xmm3
	vmulsd	(%r13,%rax,8), %xmm2, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3
	vmovsd	%xmm3, (%r11,%rax,8)
	incq	%rax
	jmp	.L2_tail
.L2_next:
	leaq	(%r13,%rdi,8), %r13		# next row
	incq	%r14
	cmpq	%r14, %rdi
	jg	.L2_row

# ----------------------------------------------------------------------
# Step 3: x = x + z
# ----------------------------------------------------------------------
	xorl	%eax, %eax
.L3_vec:
	cmpq	%rax, %r15
	jle	.L3_tail
	vmovupd	(%r11,%rax,8), %ymm2
	vaddpd	(%r12,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%r11,%rax,8)
	addq	$4, %rax
	jmp	.L3_vec
.L3_tail:
	cmpq	%rax, %rdi
	jle	.L3_done
	vmovsd	(%r11,%rax,8), %xmm2
	vaddsd	(%r12,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r11,%rax,8)
	incq	%rax
	jmp	.L3_tail
.L3_done:

# ----------------------------------------------------------------------
# Step 4: w = w + alpha * A * x   (uses A from step 1, x from steps 2-3)
# ----------------------------------------------------------------------
	movq	%rsi, %r13			# reset row pointer
	xorl	%r14d, %r14d			# i = 0
.L4_row:
	vxorpd	%ymm2, %ymm2, %ymm2		# dot-product accumulator (zero)
	xorl	%eax, %eax			# j = 0
.L4_vec:
	cmpq	%rax, %r15
	jle	.L4_reduce
	vmovupd	(%r13,%rax,8), %ymm3		# A[i][j..j+3]
	vmulpd	(%r11,%rax,8), %ymm3, %ymm3	# A[i][j]*x[j]
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$4, %rax
	jmp	.L4_vec
.L4_reduce:
	# horizontal sum of the 4 lanes of ymm2 -> xmm2
	vextractf128 $1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2		# low128 += high128
	vpermilpd $1, %xmm2, %xmm3		# swap the two 64-bit lanes
	vaddsd	%xmm3, %xmm2, %xmm2		# full sum in xmm2 lane 0
.L4_tail:
	cmpq	%rax, %rdi
	jle	.L4_store
	vmovsd	(%r13,%rax,8), %xmm3
	vmulsd	(%r11,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	incq	%rax
	jmp	.L4_tail
.L4_store:
	vmulsd	%xmm0, %xmm2, %xmm2		# alpha * dot
	vmovsd	(%r10,%r14,8), %xmm3		# w[i]
	vaddsd	%xmm3, %xmm2, %xmm2		# w[i] + alpha*dot
	vmovsd	%xmm2, (%r10,%r14,8)
	leaq	(%r13,%rdi,8), %r13		# next row
	incq	%r14
	cmpq	%r14, %rdi
	jg	.L4_row

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	gemver, .-gemver

	.section .note.GNU-stack,"",@progbits
