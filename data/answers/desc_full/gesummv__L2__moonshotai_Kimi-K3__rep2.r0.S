	.text
	.globl	gesummv
	.type	gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
#
# System V AMD64 ABI:
#   rdi  = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi  = A (row-major n x n)
#   rdx  = B (row-major n x n)
#   rcx  = tmp (final contents are not checked, so it is unused)
#   r8   = x
#   r9   = y
#
# Computes per row i:
#   y[i] = alpha * dot(A[i,:], x) + beta * dot(B[i,:], x)

gesummv:
	vmovapd	%xmm0, %xmm10		# save alpha
	vmovapd	%xmm1, %xmm11		# save beta
	movq	%rsi, %rax		# rax = pointer to current row of A
					# rdx = pointer to current row of B
	leaq	0(,%rdi,8), %r10	# r10 = row stride in bytes (8*n)
	movq	%rdi, %r11
	imulq	%rdi, %r11		# r11 = n*n
	leaq	(%rax,%r11,8), %r11	# r11 = one-past-end of A (outer loop end)
	movq	%rdi, %rsi
	andq	$-8, %rsi		# rsi = n rounded down to a multiple of 8

.Lrow:
	vxorpd	%ymm4, %ymm4, %ymm4	# A-dot accumulator, columns j+0..j+3
	vxorpd	%ymm5, %ymm5, %ymm5	# B-dot accumulator, columns j+0..j+3
	vxorpd	%ymm6, %ymm6, %ymm6	# A-dot accumulator, columns j+4..j+7
	vxorpd	%ymm7, %ymm7, %ymm7	# B-dot accumulator, columns j+4..j+7
	xorl	%ecx, %ecx		# j = 0

.Lloop8:				# process 8 columns per iteration
	cmpq	%rsi, %rcx
	jge	.Lreduce
	vmovupd	(%r8,%rcx,8), %ymm2	# x[j..j+3]
	vmovupd	32(%r8,%rcx,8), %ymm3	# x[j+4..j+7]
	vmovupd	(%rax,%rcx,8), %ymm0	# A[i][j..j+3]
	vmulpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm4, %ymm4
	vmovupd	32(%rax,%rcx,8), %ymm1	# A[i][j+4..j+7]
	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm6, %ymm6
	vmovupd	(%rdx,%rcx,8), %ymm0	# B[i][j..j+3]
	vmulpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm5, %ymm5
	vmovupd	32(%rdx,%rcx,8), %ymm1	# B[i][j+4..j+7]
	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm7, %ymm7
	addq	$8, %rcx
	jmp	.Lloop8

.Lreduce:				# horizontal sums of the accumulators
	vaddpd	%ymm6, %ymm4, %ymm4
	vaddpd	%ymm7, %ymm5, %ymm5
	vextractf128 $1, %ymm4, %xmm0
	vaddpd	%xmm0, %xmm4, %xmm4
	vunpckhpd %xmm4, %xmm4, %xmm0
	vaddsd	%xmm0, %xmm4, %xmm4	# xmm4[0] = dot(A[i,:], x) so far
	vextractf128 $1, %ymm5, %xmm1
	vaddpd	%xmm1, %xmm5, %xmm5
	vunpckhpd %xmm5, %xmm5, %xmm1
	vaddsd	%xmm1, %xmm5, %xmm5	# xmm5[0] = dot(B[i,:], x) so far

.Ltail:					# remaining n mod 8 columns (0..7)
	cmpq	%rdi, %rcx
	jge	.Lstore
	vmovsd	(%r8,%rcx,8), %xmm2	# x[j]
	vmovsd	(%rax,%rcx,8), %xmm0	# A[i][j]
	vmulsd	%xmm2, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm4, %xmm4
	vmovsd	(%rdx,%rcx,8), %xmm1	# B[i][j]
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm5, %xmm5
	incq	%rcx
	jmp	.Ltail

.Lstore:
	vmulsd	%xmm10, %xmm4, %xmm4	# alpha * dot(A[i,:], x)
	vmulsd	%xmm11, %xmm5, %xmm5	# beta  * dot(B[i,:], x)
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r9)		# y[i] = alpha*Ax + beta*Bx
	addq	$8, %r9
	addq	%r10, %rax		# advance to next row of A
	addq	%r10, %rdx		# advance to next row of B
	cmpq	%r11, %rax
	jb	.Lrow

	vzeroupper
	ret
	.size	gesummv, .-gesummv

	.section .note.GNU-stack,"",@progbits
