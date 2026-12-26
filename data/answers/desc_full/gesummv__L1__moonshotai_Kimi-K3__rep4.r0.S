	.text
	.globl	gesummv
	.type	gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# SysV AMD64 arguments:
#   rdi = n, xmm0 = alpha, xmm1 = beta
#   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

gesummv:
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n rounded down to a multiple of 4
	xorl	%r10d, %r10d		# r10 = i = 0
	testq	%rdi, %rdi
	jle	.Ldone			# (n >= 1 per spec; guard anyway)

.Lrow:
	vxorpd	%ymm2, %ymm2, %ymm2	# ymm2 = partial sums for A[i][*] * x[*]
	vxorpd	%ymm3, %ymm3, %ymm3	# ymm3 = partial sums for B[i][*] * x[*]
	xorl	%r11d, %r11d		# r11 = j = 0
	cmpq	%rax, %r11
	jae	.Lreduce		# skip vector loop if fewer than 4 columns

	# vectorized inner loop: 4 doubles per iteration
.Lvec:
	vmovupd	(%r8,%r11,8), %ymm4	# x[j..j+3]
	vmovupd	(%rsi,%r11,8), %ymm5	# A[i][j..j+3]
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	vmovupd	(%rdx,%r11,8), %ymm6	# B[i][j..j+3]
	vmulpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm3, %ymm3
	addq	$4, %r11
	cmpq	%rax, %r11
	jb	.Lvec

.Lreduce:
	# horizontal sum of ymm2 -> low double of xmm2
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vpermilpd	$1, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2
	# horizontal sum of ymm3 -> low double of xmm3
	vextractf128	$1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vpermilpd	$1, %xmm3, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3

	# scalar remainder loop for the last n % 4 columns
.Lscalar:
	cmpq	%rdi, %r11
	jae	.Lstore
	vmovsd	(%r8,%r11,8), %xmm4	# x[j]
	vmulsd	(%rsi,%r11,8), %xmm4, %xmm5	# A[i][j] * x[j]
	vaddsd	%xmm5, %xmm2, %xmm2
	vmulsd	(%rdx,%r11,8), %xmm4, %xmm5	# B[i][j] * x[j]
	vaddsd	%xmm5, %xmm3, %xmm3
	incq	%r11
	jmp	.Lscalar

.Lstore:
	vmovsd	%xmm2, (%rcx,%r10,8)	# tmp[i] = sum of A row
	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * tmp[i]
	vmulsd	%xmm1, %xmm3, %xmm3	# beta * y[i]
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r9,%r10,8)	# y[i] = alpha*tmp[i] + beta*y[i]

	leaq	(%rsi,%rdi,8), %rsi	# advance A to next row
	leaq	(%rdx,%rdi,8), %rdx	# advance B to next row
	incq	%r10
	cmpq	%rdi, %r10
	jb	.Lrow

.Ldone:
	vzeroupper
	ret

	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
