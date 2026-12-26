	.text
	.globl	gemver
	.type	gemver, @function
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
# rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = u1, rcx = v1,
# r8 = u2, r9 = v2, stack: w, x, y, z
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
	andq	$-4, %r15		# r15 = n & -4 (vector trip count)

# ---------------- Step 1: A += u1*v1^T + u2*v2^T ----------------
	movq	%rsi, %r13		# r13 = &A[i][0]
	xorq	%r14, %r14		# i = 0
.L1_rows:
	cmpq	%rdi, %r14
	jge	.L1_done
	vbroadcastsd (%rdx,%r14,8), %ymm2	# u1[i]
	vbroadcastsd (%r8,%r14,8), %ymm3	# u2[i]
	xorq	%rax, %rax		# j = 0
.L1_vec:
	cmpq	%r15, %rax
	jge	.L1_tail
	vmovupd (%r13,%rax,8), %ymm4
	vmulpd	(%rcx,%rax,8), %ymm2, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmulpd	(%r9,%rax,8), %ymm3, %ymm6
	vaddpd	%ymm6, %ymm4, %ymm4
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L1_vec
.L1_tail:
	cmpq	%rdi, %rax
	jge	.L1_next
	vmovsd	(%r13,%rax,8), %xmm4
	vmulsd	(%rcx,%rax,8), %xmm2, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmulsd	(%r9,%rax,8), %xmm3, %xmm6
	vaddsd	%xmm6, %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	incq	%rax
	jmp	.L1_tail
.L1_next:
	leaq	(%r13,%rdi,8), %r13	# advance one row (8*n bytes)
	incq	%r14
	jmp	.L1_rows
.L1_done:

# ---------------- Step 2: x += beta * A^T * y ----------------
	movq	%rsi, %r13		# r13 = &A[r][0]
	xorq	%r14, %r14		# r = 0
.L2_rows:
	cmpq	%rdi, %r14
	jge	.L2_done
	vmovsd	(%rbx,%r14,8), %xmm2	# y[r]
	vmulsd	%xmm1, %xmm2, %xmm2	# t = beta * y[r]
	vbroadcastsd %xmm2, %ymm2
	xorq	%rax, %rax		# c = 0
.L2_vec:
	cmpq	%r15, %rax
	jge	.L2_tail
	vmovupd (%r11,%rax,8), %ymm4
	vmulpd	(%r13,%rax,8), %ymm2, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r11,%rax,8)
	addq	$4, %rax
	jmp	.L2_vec
.L2_tail:
	cmpq	%rdi, %rax
	jge	.L2_next
	vmovsd	(%r11,%rax,8), %xmm4
	vmulsd	(%r13,%rax,8), %xmm2, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r11,%rax,8)
	incq	%rax
	jmp	.L2_tail
.L2_next:
	leaq	(%r13,%rdi,8), %r13
	incq	%r14
	jmp	.L2_rows
.L2_done:

# ---------------- Step 3: x += z ----------------
	xorq	%rax, %rax		# c = 0
.L3_vec:
	cmpq	%r15, %rax
	jge	.L3_tail
	vmovupd (%r11,%rax,8), %ymm4
	vaddpd	(%r12,%rax,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%r11,%rax,8)
	addq	$4, %rax
	jmp	.L3_vec
.L3_tail:
	cmpq	%rdi, %rax
	jge	.L3_done
	vmovsd	(%r11,%rax,8), %xmm4
	vaddsd	(%r12,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r11,%rax,8)
	incq	%rax
	jmp	.L3_tail
.L3_done:

# ---------------- Step 4: w += alpha * A * x ----------------
	movq	%rsi, %r13		# r13 = &A[i][0]
	xorq	%r14, %r14		# i = 0
.L4_rows:
	cmpq	%rdi, %r14
	jge	.L4_done
	vxorpd	%ymm3, %ymm3, %ymm3	# dot-product accumulator
	xorq	%rax, %rax		# j = 0
.L4_vec:
	cmpq	%r15, %rax
	jge	.L4_reduce
	vmovupd (%r11,%rax,8), %ymm4
	vmulpd	(%r13,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	addq	$4, %rax
	jmp	.L4_vec
.L4_reduce:
	vextractf128 $1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vmovhlps %xmm3, %xmm3, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3	# xmm3 = horizontal sum
.L4_tail:
	cmpq	%rdi, %rax
	jge	.L4_store
	vmovsd	(%r11,%rax,8), %xmm4
	vmulsd	(%r13,%rax,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	incq	%rax
	jmp	.L4_tail
.L4_store:
	vmulsd	%xmm0, %xmm3, %xmm3	# alpha * dot
	vaddsd	(%r10,%r14,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%r10,%r14,8)	# w[i] += alpha * dot
	leaq	(%r13,%rdi,8), %r13
	incq	%r14
	jmp	.L4_rows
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
