	.text
	.globl	trmv
	.type	trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
#   %rdi = n, %rsi = L, %rdx = x, %rcx = y
#
# For each row i:  y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
# Each row is processed as floor((i+1)/4) AVX blocks of 4 doubles
# plus a scalar tail of (i+1) % 4 elements. Only the lower triangle
# (j <= i) is ever read. All registers used are caller-saved.

trmv:
	leaq	(,%rdi,8), %r9		# r9 = row stride in bytes = 8*n
	xorl	%r8d, %r8d		# r8 = i = 0
	testq	%rdi, %rdi
	jle	.Ldone			# nothing to do if n <= 0 (n >= 1 per spec)

.Lrow:
	leaq	1(%r8), %r10		# r10 = m = i + 1 (row length)
	movq	%r10, %rax
	andq	$-4, %rax		# rax = m & -4 (vector loop bound)
	xorl	%r11d, %r11d		# r11 = j = 0
	vxorpd	%ymm0, %ymm0, %ymm0	# ymm0 = accumulator = 0

	# vector loop: consume 4 doubles per iteration while j < m & -4
.Lvec:
	cmpq	%rax, %r11
	jge	.Lvec_end
	vmovupd	(%rsi,%r11,8), %ymm1	# L[i][j..j+3]
	vmulpd	(%rdx,%r11,8), %ymm1, %ymm1	# * x[j..j+3]
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r11
	jmp	.Lvec
.Lvec_end:

	# horizontal reduction of ymm0 into xmm0:
	#   xmm0 = lo(ymm0) + hi(ymm0), then low lane += high lane
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# scalar tail: consume remaining j = m&-4 .. m-1 (0-3 iterations)
.Ltail:
	cmpq	%r10, %r11
	jge	.Ltail_end
	vmovsd	(%rsi,%r11,8), %xmm1	# L[i][j]
	vmulsd	(%rdx,%r11,8), %xmm1, %xmm1	# * x[j]
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r11
	jmp	.Ltail
.Ltail_end:

	vmovsd	%xmm0, (%rcx)		# y[i] = result

	addq	%r9, %rsi		# advance L to next row (stride 8*n bytes)
	addq	$8, %rcx		# advance to y[i+1]
	incq	%r8			# i++
	cmpq	%rdi, %r8
	jl	.Lrow			# repeat while i < n

.Ldone:
	vzeroupper
	ret

	.size	trmv, .-trmv
	.section .note.GNU-stack,"",@progbits
