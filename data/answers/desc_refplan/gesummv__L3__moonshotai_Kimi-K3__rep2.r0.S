/* gesummv: y = alpha*A*x + beta*B*x
 *
 * System V arguments:
 *   rdi = n, xmm0 = alpha, xmm1 = beta,
 *   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 *
 * A and B are n x n, row-major.  For each row i:
 *   tmp[i] = sum_j A[i][j]*x[j]
 *   y[i]   = alpha*tmp[i] + beta*sum_j B[i][j]*x[j]
 */
	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n & -4 (columns handled by vectors)
	xorl	%r10d, %r10d		# r10 = i = 0

.Lrow_loop:
	cmpq	%rdi, %r10
	jge	.Ldone

	vxorpd	%ymm2, %ymm2, %ymm2	# 4-lane accumulator for row of A
	vxorpd	%ymm3, %ymm3, %ymm3	# 4-lane accumulator for row of B
	xorl	%r11d, %r11d		# r11 = j = 0

	# vector part: columns [0, n & -4), four at a time
.Lvec_loop:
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
	jmp	.Lvec_loop

	# horizontal reductions -> scalars in low 64 bits of xmm2/xmm3
.Lreduce:
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2
	vextractf128	$1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vhaddpd	%xmm3, %xmm3, %xmm3

	# scalar part: remaining columns [n & -4, n)
.Lscalar_loop:
	cmpq	%rdi, %r11
	jge	.Lstore
	vmovsd	(%r8,%r11,8), %xmm4	# x[j]
	vmulsd	(%rsi,%r11,8), %xmm4, %xmm5	# A[i][j]*x[j]
	vaddsd	%xmm5, %xmm2, %xmm2
	vmulsd	(%rdx,%r11,8), %xmm4, %xmm5	# B[i][j]*x[j]
	vaddsd	%xmm5, %xmm3, %xmm3
	incq	%r11
	jmp	.Lscalar_loop

.Lstore:
	vmovsd	%xmm2, (%rcx,%r10,8)	# tmp[i] = A[i][:]*x
	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * A-sum
	vmulsd	%xmm1, %xmm3, %xmm3	# beta  * B-sum
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9,%r10,8)	# y[i] = alpha*A*x + beta*B*x

	leaq	(%rsi,%rdi,8), %rsi	# advance to next row of A
	leaq	(%rdx,%rdi,8), %rdx	# advance to next row of B
	incq	%r10
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	ret
	.size	gesummv, .-gesummv
