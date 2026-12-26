	.text
	.globl	gesummv
	.type	gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# %rdi = n, %xmm0 = alpha, %xmm1 = beta
# %rsi = A (advanced to current row), %rdx = B (advanced to current row)
# %rcx = tmp, %r8 = x, %r9 = y
# %r10 = i, %r11 = j, %rax = n & -4

gesummv:
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = largest multiple of 4 <= n
	xorl	%r10d, %r10d		# i = 0

.Lrow:
	cmpq	%rdi, %r10
	jae	.Ldone
	vxorpd	%ymm2, %ymm2, %ymm2	# accumulator for A row
	vxorpd	%ymm3, %ymm3, %ymm3	# accumulator for B row
	xorl	%r11d, %r11d		# j = 0

.Lvec:
	cmpq	%rax, %r11
	jae	.Lreduce
	vmovupd	(%r8,%r11,8), %ymm4	# x[j..j+3]
	vmulpd	(%rsi,%r11,8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2	# A[i][j..j+3] * x[j..j+3]
	vmulpd	(%rdx,%r11,8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3	# B[i][j..j+3] * x[j..j+3]
	addq	$4, %r11
	jmp	.Lvec

.Lreduce:
	vextractf128 $1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vpermilpd $1, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2	# xmm2 = sum of the 4 A lanes

	vextractf128 $1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vpermilpd $1, %xmm3, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3	# xmm3 = sum of the 4 B lanes

.Lscalar:
	cmpq	%rdi, %r11
	jae	.Lstore
	vmovsd	(%r8,%r11,8), %xmm4	# x[j]
	vmulsd	(%rsi,%r11,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2	# A[i][j] * x[j]
	vmulsd	(%rdx,%r11,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3	# B[i][j] * x[j]
	addq	$1, %r11
	jmp	.Lscalar

.Lstore:
	vmovsd	%xmm2, (%rcx,%r10,8)	# tmp[i] = A-sum
	vmulsd	%xmm2, %xmm0, %xmm4	# alpha * tmp[i]
	vmulsd	%xmm3, %xmm1, %xmm5	# beta * B-sum
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r9,%r10,8)	# y[i] = alpha*tmp[i] + beta*y[i]

	leaq	(%rsi,%rdi,8), %rsi	# next row of A
	leaq	(%rdx,%rdi,8), %rdx	# next row of B
	addq	$1, %r10
	jmp	.Lrow

.Ldone:
	vzeroupper
	ret

	.size	gesummv, .-gesummv
	.section .note.GNU-stack,"",@progbits
