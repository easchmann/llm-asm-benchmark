# atax: y = A^T (A x), computed row by row as in the reference loop.
#   void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V AMD64 arguments: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
# Uses only SSE2 (no AVX-512, no calls). Floating-point operations are performed
# in the same order as the reference C code, so results match bit-for-bit.

	.text
	.globl	atax
	.type	atax, @function
atax:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %r15		# r15 = x
	movq	%r8,  %rbx		# rbx = y
	movq	%r9,  %rbp		# rbp = tmp

	# Zero y[0..n)
	xorpd	%xmm0, %xmm0
	xorl	%eax, %eax
.Lzero_loop:
	cmpq	%r13, %rax
	jge	.Lzero_done
	movsd	%xmm0, (%rbx,%rax,8)
	incq	%rax
	jmp	.Lzero_loop
.Lzero_done:

	# r8 = row stride in bytes = n*8
	movq	%r13, %r8
	shlq	$3, %r8

	xorl	%r10d, %r10d		# r10 = i
	movq	%r14, %r11		# r11 = pointer to row i of A
.Lrow_loop:
	cmpq	%r12, %r10
	jge	.Lrows_done

	# tmp[i] = sum_j A[i*n+j] * x[j]   (sequential summation)
	xorpd	%xmm0, %xmm0		# acc = 0.0
	xorl	%eax, %eax
.Ldot_loop:
	cmpq	%r13, %rax
	jge	.Ldot_done
	movsd	(%r11,%rax,8), %xmm1
	mulsd	(%r15,%rax,8), %xmm1
	addsd	%xmm1, %xmm0
	incq	%rax
	jmp	.Ldot_loop
.Ldot_done:
	movsd	%xmm0, (%rbp,%r10,8)	# tmp[i] = acc
	unpcklpd %xmm0, %xmm0		# xmm0 = {t, t}

	# y[j] += A[i*n+j] * t  (vectorized by 2, then scalar tail)
	xorl	%eax, %eax
.Laxpy_vec:
	leaq	2(%rax), %rdx
	cmpq	%r13, %rdx
	jg	.Laxpy_tail
	movupd	(%r11,%rax,8), %xmm1
	mulpd	%xmm0, %xmm1
	movupd	(%rbx,%rax,8), %xmm2
	addpd	%xmm2, %xmm1
	movupd	%xmm1, (%rbx,%rax,8)
	addq	$2, %rax
	jmp	.Laxpy_vec
.Laxpy_tail:
	cmpq	%r13, %rax
	jge	.Laxpy_done
	movsd	(%r11,%rax,8), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	(%rbx,%rax,8), %xmm1
	movsd	%xmm1, (%rbx,%rax,8)
	incq	%rax
	jmp	.Laxpy_tail
.Laxpy_done:

	addq	%r8, %r11		# advance to next row
	incq	%r10
	jmp	.Lrow_loop
.Lrows_done:

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	atax, .-atax

	.section	.note.GNU-stack,"",@progbits
