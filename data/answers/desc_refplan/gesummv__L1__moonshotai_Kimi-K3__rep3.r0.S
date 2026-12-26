	.text
	.globl	gesummv
	.type	gesummv, @function
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
# rdi = n, xmm0 = alpha, xmm1 = beta
# rsi = A (row ptr), rdx = B (row ptr), rcx = tmp, r8 = x, r9 = y
# r10 = i, r11 = j, rax = n & -4
# ymm2 = A-row partial sums, ymm3 = B-row partial sums, ymm4/ymm5 = temps
gesummv:
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n rounded down to multiple of 4
	xorl	%r10d, %r10d		# i = 0
.Lrow:
	vxorpd	%ymm2, %ymm2, %ymm2	# accumulator for A row
	vxorpd	%ymm3, %ymm3, %ymm3	# accumulator for B row
	xorl	%r11d, %r11d		# j = 0
.Lvec:
	cmpq	%rax, %r11
	jge	.Lreduce
	vmovupd	(%r8,%r11,8), %ymm4	# x[j..j+3]
	vmovupd	(%rsi,%r11,8), %ymm5	# A[i][j..j+3]
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	vmovupd	(%rdx,%r11,8), %ymm5	# B[i][j..j+3]
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3
	addq	$4, %r11
	jmp	.Lvec
.Lreduce:
	# horizontal sum of ymm2 into xmm2
	vextractf128 $1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2
	# horizontal sum of ymm3 into xmm3
	vextractf128 $1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vunpckhpd %xmm3, %xmm3, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
.Lscalar:
	cmpq	%rdi, %r11
	jge	.Lstore
	vmovsd	(%r8,%r11,8), %xmm4	# x[j]
	vmulsd	(%rsi,%r11,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2	# += A[i][j] * x[j]
	vmulsd	(%rdx,%r11,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3	# += B[i][j] * x[j]
	incq	%r11
	jmp	.Lscalar
.Lstore:
	vmovsd	%xmm2, (%rcx,%r10,8)	# tmp[i] = sumA
	vmulsd	%xmm0, %xmm2, %xmm4	# alpha * sumA
	vmulsd	%xmm1, %xmm3, %xmm5	# beta * sumB
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r9,%r10,8)	# y[i] = alpha*tmp[i] + beta*sumB
	leaq	(%rsi,%rdi,8), %rsi	# advance A to next row
	leaq	(%rdx,%rdi,8), %rdx	# advance B to next row
	incq	%r10
	cmpq	%rdi, %r10
	jl	.Lrow
	vzeroupper
	ret
	.size	gesummv, .-gesummv
	.section .note.GNU-stack,"",@progbits
