	.text
	.globl	trmv
	.type	trmv, @function
# void trmv(long n, const double *L, const double *x, double *y)
#  rdi = n, rsi = L, rdx = x, rcx = y
#  L is row-major n x n; use only lower triangle (j <= i):
#  y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
trmv:
	xorl	%r8d, %r8d			# i = 0
.Lrow:
	cmpq	%rdi, %r8
	jge	.Ldone
	movq	%r8, %r9
	imulq	%rdi, %r9			# r9 = i*n
	leaq	(%rsi,%r9,8), %r9		# r9 = &L[i][0]
	leaq	1(%r8), %r10			# len = i+1
	xorl	%r11d, %r11d			# j = 0
	vxorpd	%ymm0, %ymm0, %ymm0		# 4 accumulators
	movq	%r10, %rax
	shrq	$2, %rax			# rax = len/4 full blocks
	testq	%rax, %rax
	jz	.Ltail
.Lvec:
	vmovupd	(%r9,%r11,8), %ymm1
	vmulpd	(%rdx,%r11,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r11
	decq	%rax
	jnz	.Lvec
	# horizontal sum of ymm0 into low scalar of xmm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
.Ltail:
	cmpq	%r10, %r11
	jge	.Lstore
.Ltail1:
	vmovsd	(%r9,%r11,8), %xmm1
	vmulsd	(%rdx,%r11,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r11
	cmpq	%r10, %r11
	jl	.Ltail1
.Lstore:
	vmovsd	%xmm0, (%rcx,%r8,8)		# y[i] = sum
	incq	%r8
	jmp	.Lrow
.Ldone:
	vzeroupper
	ret
	.size	trmv, .-trmv

	.section	.note.GNU-stack,"",@progbits
