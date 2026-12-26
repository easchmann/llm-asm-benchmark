	.text
	.globl	gesummv
	.type	gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# n = rdi, alpha = xmm0, beta = xmm1
# A = rsi, B = rdx, tmp = rcx, x = r8, y = r9
# i = r10, j = r11, n & -4 = rax

gesummv:
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = number of columns handled by vector loop
	xorl	%r10d, %r10d		# i = 0
.Lrow:
	cmpq	%rdi, %r10
	jge	.Ldone
	vxorpd	%ymm2, %ymm2, %ymm2	# A row sum
	vxorpd	%ymm3, %ymm3, %ymm3	# B row sum
	xorl	%r11d, %r11d		# j = 0
.Lvec:
	cmpq	%rax, %r11
	jge	.Lvecend
	vmovupd	(%r8,%r11,8), %ymm4	# x[j..j+3]
	vmovupd	(%rsi,%r11,8), %ymm5	# A[i][j..j+3]
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	vmovupd	(%rdx,%r11,8), %ymm5	# B[i][j..j+3]
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3
	addq	$4, %r11
	jmp	.Lvec
.Lvecend:
	# reduce ymm2 to scalar in xmm2
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vpermilpd	$1, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2
	# reduce ymm3 to scalar in xmm3
	vextractf128	$1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vpermilpd	$1, %xmm3, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
.Lscalar:
	cmpq	%rdi, %r11
	jge	.Lstore
	vmovsd	(%r8,%r11,8), %xmm4	# x[j]
	vmulsd	(%rsi,%r11,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2
	vmulsd	(%rdx,%r11,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3
	incq	%r11
	jmp	.Lscalar
.Lstore:
	vmovsd	%xmm2, (%rcx,%r10,8)	# tmp[i] = A row sum
	vmulsd	%xmm2, %xmm0, %xmm4	# alpha * A sum
	vmulsd	%xmm3, %xmm1, %xmm5	# beta * B sum
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r9,%r10,8)	# y[i]
	leaq	(%rsi,%rdi,8), %rsi	# advance to next row of A
	leaq	(%rdx,%rdi,8), %rdx	# advance to next row of B
	incq	%r10
	jmp	.Lrow
.Ldone:
	vzeroupper
	ret

	.size	gesummv, .-gesummv
	.section	.note.GNU-stack,"",@progbits
