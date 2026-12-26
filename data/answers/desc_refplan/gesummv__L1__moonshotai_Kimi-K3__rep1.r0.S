	.text
	.globl	gesummv
	.type	gesummv, @function
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
# n = rdi, alpha = xmm0, beta = xmm1
# A = rsi, B = rdx, tmp = rcx, x = r8, y = r9
# r10 = i, r11 = j, rax = n & -4
gesummv:
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n rounded down to multiple of 4
	xorl	%r10d, %r10d		# i = 0
.Lrow_loop:
	cmpq	%rdi, %r10
	jge	.Ldone
	vxorpd	%ymm2, %ymm2, %ymm2	# A-row sum accumulator
	vxorpd	%ymm3, %ymm3, %ymm3	# B-row sum accumulator
	xorl	%r11d, %r11d		# j = 0
.Lvec_loop:
	cmpq	%rax, %r11
	jge	.Lvec_end
	vmovupd	(%r8,%r11,8), %ymm4	# x[j..j+3]
	vmovupd	(%rsi,%r11,8), %ymm5	# A[i][j..j+3]
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	vmovupd	(%rdx,%r11,8), %ymm5	# B[i][j..j+3]
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3
	addq	$4, %r11
	jmp	.Lvec_loop
.Lvec_end:
	# reduce ymm2 (A sum) to scalar in xmm2
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2
	# reduce ymm3 (B sum) to scalar in xmm3
	vextractf128	$1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vunpckhpd	%xmm3, %xmm3, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
.Lscalar_loop:
	cmpq	%rdi, %r11
	jge	.Lscalar_end
	vmovsd	(%r8,%r11,8), %xmm4	# x[j]
	vmovsd	(%rsi,%r11,8), %xmm5	# A[i][j]
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2
	vmovsd	(%rdx,%r11,8), %xmm5	# B[i][j]
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3
	incq	%r11
	jmp	.Lscalar_loop
.Lscalar_end:
	vmovsd	%xmm2, (%rcx,%r10,8)	# tmp[i] = A-row sum
	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * tmp[i]
	vmulsd	%xmm1, %xmm3, %xmm3	# beta * (B-row sum)
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9,%r10,8)	# y[i] = alpha*tmp[i] + beta*Bsum
	leaq	(%rsi,%rdi,8), %rsi	# advance A row pointer by 8*n
	leaq	(%rdx,%rdi,8), %rdx	# advance B row pointer by 8*n
	incq	%r10
	jmp	.Lrow_loop
.Ldone:
	vzeroupper
	ret
	.size	gesummv, .-gesummv
	.section	.note.GNU-stack,"",@progbits
