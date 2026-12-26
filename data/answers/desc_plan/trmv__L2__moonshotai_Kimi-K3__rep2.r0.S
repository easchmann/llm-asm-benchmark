# void trmv(long n, const double *L, const double *x, double *y)
#
# Computes y = L x where L is an n x n, row-major, lower-triangular matrix
# (only elements j <= i are read; the upper triangle is never touched).
#
# System V AMD64 arguments:
#   rdi = n, rsi = L, rdx = x, rcx = y
#
# Register use:
#   r8  = &L[i,0] (row pointer, advanced by 8*n per row)
#   r9  = 8*n, row stride in bytes
#   r10 = &y[i]
#   r11 = m = i+1, valid length of the current row
#   rax = j, element index within the row (shared by all phases)
#   rbx = per-row scratch bound (callee-saved: pushed/popped)
#   ymm0, ymm1 = vector accumulators; xmm0 = running scalar sum
#   ymm2, ymm3, xmm1 = loads / reduction scratch
#
# No calls, no aligned-access assumptions (only vmovupd / vmovsd).

	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	pushq	%rbx
	leaq	(,%rdi,8), %r9		# r9  = row stride = 8*n bytes
	movq	%rsi, %r8		# r8  = &L[0,0]
	movq	%rcx, %r10		# r10 = &y[0]
	movl	$1, %r11d		# r11 = m = i+1 = 1

.Lrow:
	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator 0 := 0
	vxorpd	%ymm1, %ymm1, %ymm1	# accumulator 1 := 0
	xorl	%eax, %eax		# j = 0
	movq	%r11, %rbx
	andq	$-8, %rbx		# rbx = m & -8 (bound for 8x unrolled phase)

	# Main vector phase: 8 elements per iteration, exactly floor(m/8) times.
.Lmain8:
	cmpq	%rbx, %rax
	jge	.Lmain8_done
	vmovupd	(%r8,%rax,8), %ymm2
	vmulpd	(%rdx,%rax,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	32(%r8,%rax,8), %ymm3
	vmulpd	32(%rdx,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1
	addq	$8, %rax
	jmp	.Lmain8
.Lmain8_done:

	# Single-vector phase: 4 more elements if (m mod 8) >= 4, at most once.
	leaq	4(%rax), %rbx
	cmpq	%r11, %rbx		# run only if j + 4 <= m
	jg	.Lvec4_done
	vmovupd	(%r8,%rax,8), %ymm2
	vmulpd	(%rdx,%rax,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$4, %rax
.Lvec4_done:

	# Horizontal reduction: ymm0+ymm1 -> low double of xmm0.
	vaddpd	%ymm1, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# Scalar remainder: exactly m mod 4 iterations (0..3).
.Ltail:
	cmpq	%r11, %rax
	jge	.Ltail_done
	vmovsd	(%r8,%rax,8), %xmm1	# L[i,j]
	vmulsd	(%rdx,%rax,8), %xmm1, %xmm1	# * x[j]
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	jmp	.Ltail
.Ltail_done:

	vmovsd	%xmm0, (%r10)		# y[i] = row dot product
	addq	%r9, %r8		# next row of L (advance by 8*n bytes)
	addq	$8, %r10		# next element of y
	incq	%r11			# m++ (next row's valid length)
	cmpq	%rdi, %r11
	jle	.Lrow			# continue while m <= n

	vzeroupper
	popq	%rbx
	ret
	.size	trmv, .-trmv

	.section .note.GNU-stack,"",@progbits
