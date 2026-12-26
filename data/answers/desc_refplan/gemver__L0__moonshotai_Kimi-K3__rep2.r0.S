	.text
	.globl	gemver
	.type	gemver, @function
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x, const double *y,
#             const double *z)
# rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
# stack args (after 5 pushes): 48(%rsp)=w, 56(%rsp)=x, 64(%rsp)=y, 72(%rsp)=z
gemver:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	48(%rsp), %r10		# r10 = w
	movq	56(%rsp), %r11		# r11 = x
	movq	64(%rsp), %rbx		# rbx = y
	movq	72(%rsp), %r12		# r12 = z

	movq	%rdi, %r15
	andq	$-4, %r15		# r15 = n & -4 (vector column bound)

	vbroadcastsd	%xmm0, %ymm0	# alpha in all lanes (low lane unchanged)
	vbroadcastsd	%xmm1, %ymm1	# beta in all lanes (low lane unchanged)

# ---- step 1: A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
	xorq	%r14, %r14		# i = 0
	movq	%rsi, %r13		# r13 = &A[i][0]
.Ls1_row:
	vbroadcastsd	(%rdx,%r14,8), %ymm4	# u1[i]
	vbroadcastsd	(%r8,%r14,8), %ymm5	# u2[i]
	xorq	%rax, %rax		# j = 0
.Ls1_vec:
	cmpq	%r15, %rax
	jge	.Ls1_tail
	vmovupd	(%r13,%rax,8), %ymm3
	vmulpd	(%rcx,%rax,8), %ymm4, %ymm6	# u1[i]*v1[j]
	vaddpd	%ymm6, %ymm3, %ymm3
	vmulpd	(%r9,%rax,8), %ymm5, %ymm7	# u2[i]*v2[j]
	vaddpd	%ymm7, %ymm3, %ymm3
	vmovupd	%ymm3, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Ls1_vec
.Ls1_tail:
	cmpq	%rdi, %rax
	jge	.Ls1_next
	vmovsd	(%r13,%rax,8), %xmm3
	vmulsd	(%rcx,%rax,8), %xmm4, %xmm6
	vaddsd	%xmm6, %xmm3, %xmm3
	vmulsd	(%r9,%rax,8), %xmm5, %xmm7
	vaddsd	%xmm7, %xmm3, %xmm3
	vmovsd	%xmm3, (%r13,%rax,8)
	incq	%rax
	jmp	.Ls1_tail
.Ls1_next:
	leaq	(%r13,%rdi,8), %r13	# next row of A
	incq	%r14
	cmpq	%rdi, %r14
	jl	.Ls1_row

# ---- step 2: x[c] = x[c] + beta*A[r][c]*y[r]  (A already fully updated)
	xorq	%r14, %r14		# r = 0
	movq	%rsi, %r13		# r13 = &A[r][0]
.Ls2_row:
	vbroadcastsd	(%rbx,%r14,8), %ymm4	# y[r]
	xorq	%rax, %rax		# c = 0
.Ls2_vec:
	cmpq	%r15, %rax
	jge	.Ls2_tail
	vmulpd	(%r13,%rax,8), %ymm1, %ymm5	# beta*A[r][c]
	vmulpd	%ymm4, %ymm5, %ymm5		# (beta*A[r][c])*y[r]
	vaddpd	(%r11,%rax,8), %ymm5, %ymm5	# x[c] + ...
	vmovupd	%ymm5, (%r11,%rax,8)
	addq	$4, %rax
	jmp	.Ls2_vec
.Ls2_tail:
	cmpq	%rdi, %rax
	jge	.Ls2_next
	vmovsd	(%r13,%rax,8), %xmm5
	vmulsd	%xmm1, %xmm5, %xmm5		# beta*A[r][c]
	vmulsd	%xmm4, %xmm5, %xmm5		# *y[r]
	vaddsd	(%r11,%rax,8), %xmm5, %xmm5
	vmovsd	%xmm5, (%r11,%rax,8)
	incq	%rax
	jmp	.Ls2_tail
.Ls2_next:
	leaq	(%r13,%rdi,8), %r13
	incq	%r14
	cmpq	%rdi, %r14
	jl	.Ls2_row

# ---- step 3: x[c] = x[c] + z[c]
	xorq	%rax, %rax		# c = 0
.Ls3_vec:
	cmpq	%r15, %rax
	jge	.Ls3_tail
	vmovupd	(%r11,%rax,8), %ymm4
	vaddpd	(%r12,%rax,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%r11,%rax,8)
	addq	$4, %rax
	jmp	.Ls3_vec
.Ls3_tail:
	cmpq	%rdi, %rax
	jge	.Ls4_init
	vmovsd	(%r11,%rax,8), %xmm4
	vaddsd	(%r12,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r11,%rax,8)
	incq	%rax
	jmp	.Ls3_tail

# ---- step 4: w[i] = w[i] + sum_j alpha*A[i][j]*x[j]  (x already final)
.Ls4_init:
	xorq	%r14, %r14		# i = 0
	movq	%rsi, %r13		# r13 = &A[i][0]
.Ls4_row:
	vxorpd	%ymm4, %ymm4, %ymm4	# dot-product accumulator
	xorq	%rax, %rax		# j = 0
.Ls4_vec:
	cmpq	%r15, %rax
	jge	.Ls4_reduce
	vmulpd	(%r13,%rax,8), %ymm0, %ymm5	# alpha*A[i][j]
	vmulpd	(%r11,%rax,8), %ymm5, %ymm5	# (alpha*A[i][j])*x[j]
	vaddpd	%ymm5, %ymm4, %ymm4
	addq	$4, %rax
	jmp	.Ls4_vec
.Ls4_reduce:
	vextractf128	$1, %ymm4, %xmm5
	vaddpd	%xmm5, %xmm4, %xmm4
	vunpckhpd	%xmm4, %xmm4, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4	# xmm4 = lane sum
.Ls4_tail:
	cmpq	%rdi, %rax
	jge	.Ls4_store
	vmovsd	(%r13,%rax,8), %xmm5
	vmulsd	%xmm0, %xmm5, %xmm5		# alpha*A[i][j]
	vmulsd	(%r11,%rax,8), %xmm5, %xmm5	# *x[j]
	vaddsd	%xmm5, %xmm4, %xmm4
	incq	%rax
	jmp	.Ls4_tail
.Ls4_store:
	vaddsd	(%r10,%r14,8), %xmm4, %xmm4	# w[i] + alpha*dot
	vmovsd	%xmm4, (%r10,%r14,8)
	leaq	(%r13,%rdi,8), %r13
	incq	%r14
	cmpq	%rdi, %r14
	jl	.Ls4_row

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	gemver, .-gemver
	.section	.note.GNU-stack,"",@progbits
