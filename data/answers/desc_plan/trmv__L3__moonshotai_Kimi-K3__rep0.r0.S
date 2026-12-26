	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	# rdi = n, rsi = L, rdx = x, rcx = y
	leaq	(,%rdi,8), %r9		# r9  = 8*n = row stride in bytes
	movq	%rsi, %r8		# r8  = pointer to current row of L
	movl	$1, %r11d		# r11 = m = i+1 (current row length)

.Lrow:					# outer loop over rows, m = i+1
	movq	%r11, %rax
	andq	$-4, %rax		# rax = full = m & ~3 (vector portion)
	vxorpd	%ymm0, %ymm0, %ymm0	# ymm0 = 0 (4 partial sums)
	xorl	%r10d, %r10d		# r10 = j = 0

	cmpq	%rax, %r10
	jge	.Lreduce		# skip vector loop when full == 0
.Lvec:
	vmovupd	(%r8,%r10,8), %ymm1	# L[i][j..j+3]
	vmulpd	(%rdx,%r10,8), %ymm1, %ymm1	# * x[j..j+3]
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r10
	cmpq	%rax, %r10
	jl	.Lvec

.Lreduce:				# horizontal sum of ymm0 -> xmm0 (low)
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# two 128-bit lane sums
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	# total in low lane of xmm0

	cmpq	%r11, %r10
	jge	.Lstore			# skip tail when m % 4 == 0
.Ltail:					# scalar tail: j = full .. m-1
	vmovsd	(%r8,%r10,8), %xmm1	# L[i][j]
	vmulsd	(%rdx,%r10,8), %xmm1, %xmm1	# * x[j]
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r10
	cmpq	%r11, %r10
	jl	.Ltail

.Lstore:
	vmovsd	%xmm0, (%rcx)		# y[i] = dot product
	addq	%r9, %r8		# next row of L
	addq	$8, %rcx		# next element of y
	incq	%r11			# m++
	cmpq	%rdi, %r11
	jle	.Lrow			# while m <= n

	vzeroupper
	ret
	.size	trmv, .-trmv
	.section .note.GNU-stack,"",@progbits
