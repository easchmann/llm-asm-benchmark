	.text
	.globl	spmv
	.type	spmv, @function
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
# rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
# r8 = val, r9 = x, 8(%rsp) = y
spmv:
	movq	8(%rsp), %r10		# r10 = y (7th argument, on stack)
	pushq	%rbx
	testq	%rdi, %rdi
	jle	.Ldone
	movq	(%rdx), %rsi		# rowptr[0]
	leaq	(%r8,%rsi,8), %r11	# running val pointer
	leaq	(%rcx,%rsi,8), %rax	# running col pointer
	.p2align 4
.Lrow:
	movq	8(%rdx), %rsi		# rowptr[i+1]
	subq	(%rdx), %rsi		# rsi = number of nonzeros in this row
	addq	$8, %rdx
	vxorpd	%xmm0, %xmm0, %xmm0	# four partial sums
	vxorpd	%xmm1, %xmm1, %xmm1
	vxorpd	%xmm2, %xmm2, %xmm2
	vxorpd	%xmm3, %xmm3, %xmm3
	cmpq	$4, %rsi
	jl	.Ltail
	.p2align 4
.Lrow4:
	vmovsd	(%r11), %xmm4
	movq	(%rax), %rbx
	vmulsd	(%r9,%rbx,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	vmovsd	8(%r11), %xmm5
	movq	8(%rax), %rbx
	vmulsd	(%r9,%rbx,8), %xmm5, %xmm5
	vaddsd	%xmm5, %xmm1, %xmm1
	vmovsd	16(%r11), %xmm6
	movq	16(%rax), %rbx
	vmulsd	(%r9,%rbx,8), %xmm6, %xmm6
	vaddsd	%xmm6, %xmm2, %xmm2
	vmovsd	24(%r11), %xmm7
	movq	24(%rax), %rbx
	vmulsd	(%r9,%rbx,8), %xmm7, %xmm7
	vaddsd	%xmm7, %xmm3, %xmm3
	addq	$32, %r11
	addq	$32, %rax
	subq	$4, %rsi
	cmpq	$4, %rsi
	jge	.Lrow4
.Ltail:
	testq	%rsi, %rsi
	jle	.Lfin
.Lrow1:
	vmovsd	(%r11), %xmm4
	movq	(%rax), %rbx
	vmulsd	(%r9,%rbx,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	addq	$8, %r11
	addq	$8, %rax
	decq	%rsi
	jne	.Lrow1
.Lfin:
	vaddsd	%xmm1, %xmm0, %xmm0	# reduce partial sums
	vaddsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%r10)		# y[i] = sum
	addq	$8, %r10
	decq	%rdi
	jne	.Lrow
.Ldone:
	popq	%rbx
	ret
	.size	spmv, .-spmv
	.section	.note.GNU-stack,"",@progbits
