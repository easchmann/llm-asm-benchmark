# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# x1 += A * y_1 ; x2 += A^T * y_2
# GNU assembler, AT&T syntax, System V AMD64, AVX

	.text
	.globl	mvt
	.type	mvt, @function
mvt:
# %rdi = n, %rsi = x1, %rdx = x2, %rcx = y_1, %r8 = y_2, %r9 = A
	movq	%rdi, %rax
	andq	$-4, %rax		# %rax = n & -4 (vector part length)
	xorl	%r10d, %r10d		# i = 0
# %r9 walks the rows of A, advancing by 8*n bytes per row

.Lrow:
	cmpq	%rdi, %r10		# i < n ?
	jae	.Ldone

	vxorpd	%ymm2, %ymm2, %ymm2	# dot product accumulator (row i . y_1)
	vbroadcastsd	(%r8,%r10,8), %ymm3	# y_2[i] broadcast

	xorl	%r11d, %r11d		# j = 0
.Lvec:
	cmpq	%rax, %r11		# j < n & -4 ?
	jae	.Lvecend
	vmovupd	(%r9,%r11,8), %ymm4		# A[i][j..j+3]
	vmulpd	%ymm3, %ymm4, %ymm5		# A[i][j..j+3] * y_2[i]
	vmulpd	(%rcx,%r11,8), %ymm4, %ymm1	# A[i][j..j+3] * y_1[j..j+3]
	vaddpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%rdx,%r11,8), %ymm5, %ymm5	# x2[j..j+3] += ...
	vmovupd	%ymm5, (%rdx,%r11,8)
	addq	$4, %r11
	jmp	.Lvec
.Lvecend:
	# reduce %ymm2 (four lanes) to a scalar in %xmm0
	vhaddpd	%ymm2, %ymm2, %ymm2
	vhaddpd	%ymm2, %ymm2, %ymm2
	vextractf128	$1, %ymm2, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0

	vxorpd	%xmm1, %xmm1, %xmm1	# scalar tail accumulator
	movq	%rax, %r11		# j = n & -4
.Ltail:
	cmpq	%rdi, %r11		# j < n ?
	jae	.Ltailend
	vmovsd	(%r9,%r11,8), %xmm4		# A[i][j]
	vmulsd	%xmm3, %xmm4, %xmm6		# A[i][j] * y_2[i]
	vmovsd	(%rdx,%r11,8), %xmm5		# x2[j]
	vaddsd	%xmm6, %xmm5, %xmm5
	vmovsd	%xmm5, (%rdx,%r11,8)
	vmulsd	(%rcx,%r11,8), %xmm4, %xmm4	# A[i][j] * y_1[j]
	vaddsd	%xmm4, %xmm1, %xmm1
	incq	%r11
	jmp	.Ltail
.Ltailend:
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%rsi,%r10,8), %xmm4		# x1[i]
	vaddsd	%xmm0, %xmm4, %xmm4
	vmovsd	%xmm4, (%rsi,%r10,8)

	leaq	(%r9,%rdi,8), %r9	# advance to next row of A
	incq	%r10
	jmp	.Lrow

.Ldone:
	vzeroupper
	ret
	.size	mvt, .-mvt
