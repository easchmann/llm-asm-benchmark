# spmv: sparse matrix (CSR) times dense vector, y = A * x
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 arguments:
#   rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
#   r8  = val,   r9  = x,     stack: 8(%rsp) at entry = y

	.text
	.globl spmv
	.type  spmv, @function
spmv:
	# Save callee-saved registers we use.
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	# y is the first stack argument; after the 5 pushes (40 bytes)
	# the return address sits at 40(%rsp), so y is at 48(%rsp).
	movq	48(%rsp), %r10		# r10 = y

	xorl	%r11d, %r11d		# r11 = i = 0

	.p2align 4
.Lrow_loop:
	cmpq	%rdi, %r11		# i < nrows ?
	jge	.Ldone

	# k = rowptr[i], end = rowptr[i+1]
	movq	(%rdx,%r11,8), %rax	# rax = k
	leaq	1(%r11), %rsi
	movq	(%rdx,%rsi,8), %rbx	# rbx = end = rowptr[i+1]

	# four scalar accumulators for ILP within a row
	vxorpd	%xmm0, %xmm0, %xmm0	# s0
	vxorpd	%xmm1, %xmm1, %xmm1	# s1
	vxorpd	%xmm2, %xmm2, %xmm2	# s2
	vxorpd	%xmm3, %xmm3, %xmm3	# s3

	cmpq	%rbx, %rax		# empty row?
	jge	.Lstore_row

	# 4-way unrolled main loop: while k + 4 <= end
	leaq	-3(%rbx), %rbp		# rbp = end - 3
	.p2align 4
.Linner4:
	cmpq	%rbp, %rax
	jge	.Ltail

	movq	(%rcx,%rax,8), %rsi	# col[k]
	movq	8(%rcx,%rax,8), %r12	# col[k+1]
	movq	16(%rcx,%rax,8), %r13	# col[k+2]
	movq	24(%rcx,%rax,8), %r14	# col[k+3]

	vmovsd	(%r8,%rax,8), %xmm4	# val[k]
	vmulsd	(%r9,%rsi,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0

	vmovsd	8(%r8,%rax,8), %xmm4
	vmulsd	(%r9,%r12,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm1, %xmm1

	vmovsd	16(%r8,%rax,8), %xmm4
	vmulsd	(%r9,%r13,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	vmovsd	24(%r8,%rax,8), %xmm4
	vmulsd	(%r9,%r14,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3

	addq	$4, %rax
	jmp	.Linner4

	# remainder: 0..3 scalar elements into s0
.Ltail:
	cmpq	%rbx, %rax
	jge	.Lcombine
	.p2align 4
.Ltail_loop:
	movq	(%rcx,%rax,8), %rsi	# col[k]
	vmovsd	(%r8,%rax,8), %xmm4	# val[k]
	vmulsd	(%r9,%rsi,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	incq	%rax
	cmpq	%rbx, %rax
	jl	.Ltail_loop

.Lcombine:
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0
	vaddsd	%xmm3, %xmm0, %xmm0

.Lstore_row:
	vmovsd	%xmm0, (%r10,%r11,8)	# y[i] = s

	incq	%r11
	jmp	.Lrow_loop

.Ldone:
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	spmv, .-spmv
	.section .note.GNU-stack,"",@progbits
