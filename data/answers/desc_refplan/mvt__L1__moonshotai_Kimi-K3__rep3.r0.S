	.text
	.globl	mvt
	.type	mvt, @function

# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
# System V arguments:
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Register use inside (all caller-saved, nothing saved/restored):
#   r9  = pointer to current row of A, advanced by 8*n per row
#   r10 = row index i
#   r11 = column index j
#   rax = n & -4          (number of columns handled by the vector loop)
#   ymm2 = 4-lane accumulator for dot(row i, y_1)
#   ymm3 = y_2[i] broadcast to all four lanes
#   ymm4, ymm5 = temporaries

mvt:
	movq	%rdi, %rax
	andq	$-4, %rax			# rax = n & -4
	xorl	%r10d, %r10d			# i = 0

.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2		# dot product accumulator = 0
	vbroadcastsd (%r8,%r10,8), %ymm3	# ymm3 = y_2[i] in all lanes
	xorl	%r11d, %r11d			# j = 0

	# vector part: 4 columns per iteration, j < (n & -4)
.Lvec_loop:
	cmpq	%rax, %r11
	jge	.Lvec_done
	vmovupd	(%r9,%r11,8), %ymm4		# ymm4 = A[i][j..j+3]
	vmulpd	(%rcx,%r11,8), %ymm4, %ymm5	# A[i][j..] * y_1[j..]
	vaddpd	%ymm5, %ymm2, %ymm2		# accumulate dot product
	vmulpd	%ymm3, %ymm4, %ymm4		# A[i][j..] * y_2[i]
	vaddpd	(%rdx,%r11,8), %ymm4, %ymm5	# + x2[j..j+3]
	vmovupd	%ymm5, (%rdx,%r11,8)		# store x2[j..j+3]
	addq	$4, %r11
	jmp	.Lvec_loop
.Lvec_done:

	# reduce ymm2's four lanes into the low lane of xmm2
	vextractf128 $1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2		# xmm2 = scalar sum so far

	# scalar part: remaining columns, j < n
.Lscalar_loop:
	cmpq	%rdi, %r11
	jge	.Lscalar_done
	vmovsd	(%r9,%r11,8), %xmm4		# xmm4 = A[i][j]
	vmulsd	(%rcx,%r11,8), %xmm4, %xmm5	# A[i][j] * y_1[j]
	vaddsd	%xmm5, %xmm2, %xmm2		# accumulate dot product
	vmulsd	%xmm3, %xmm4, %xmm4		# A[i][j] * y_2[i] (low lane)
	vaddsd	(%rdx,%r11,8), %xmm4, %xmm5	# + x2[j]
	vmovsd	%xmm5, (%rdx,%r11,8)		# store x2[j]
	incq	%r11
	jmp	.Lscalar_loop
.Lscalar_done:

	# x1[i] += sum
	vaddsd	(%rsi,%r10,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rsi,%r10,8)

	leaq	(%r9,%rdi,8), %r9		# advance A to next row (8*n bytes)
	incq	%r10
	cmpq	%rdi, %r10
	jl	.Lrow_loop

	vzeroupper
	ret
	.size	mvt, .-mvt

	.section .note.GNU-stack,"",@progbits
