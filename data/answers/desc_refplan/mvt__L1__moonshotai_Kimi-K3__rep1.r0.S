	.text
	.globl	mvt
	.type	mvt, @function

# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Register use inside the loop:
#   r9  = pointer to current row of A (advances by 8*n each row)
#   r10 = i (row index)
#   r11 = j (column index)
#   rax = n & -4 (vector loop bound)
#   ymm2 = 4-lane dot-product accumulator for row i with y_1
#   ymm3 = y_2[i] broadcast to all 4 lanes
#   ymm4, ymm5 = temporaries

mvt:
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n & -4
	xorl	%r10d, %r10d		# i = 0
	testq	%rdi, %rdi
	jle	.Ldone

.Lrow:
	vxorpd	%ymm2, %ymm2, %ymm2	# dot accumulator = 0
	vbroadcastsd (%r8,%r10,8), %ymm3	# ymm3 = y_2[i] x 4
	xorl	%r11d, %r11d		# j = 0

	# Vector part: process 4 columns at a time
.Lvec:
	cmpq	%rax, %r11
	jge	.Lreduce
	vmovupd	(%r9,%r11,8), %ymm4	# ymm4 = A[i][j..j+3]
	vmovupd	(%rcx,%r11,8), %ymm5	# ymm5 = y_1[j..j+3]
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2	# acc += A * y_1
	vmovupd	(%rdx,%r11,8), %ymm5	# ymm5 = x2[j..j+3]
	vmulpd	%ymm3, %ymm4, %ymm4	# A * y_2[i]
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm5, (%rdx,%r11,8)	# x2[j..j+3] += A * y_2[i]
	addq	$4, %r11
	jmp	.Lvec

	# Horizontal reduction of ymm2 into scalar xmm2
.Lreduce:
	vextractf128 $1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2	# fold upper 128 into lower
	vunpckhpd %xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2	# xmm2[0] = total so far

	# Scalar part: remaining columns (j up to n)
.Lscalar:
	cmpq	%rdi, %r11
	jge	.Lstore
	vmovsd	(%r9,%r11,8), %xmm4	# xmm4 = A[i][j]
	vmovsd	(%rcx,%r11,8), %xmm5	# xmm5 = y_1[j]
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2	# acc += A * y_1[j]
	vmovsd	(%rdx,%r11,8), %xmm5	# xmm5 = x2[j]
	vmulsd	%xmm3, %xmm4, %xmm4	# A * y_2[i] (low lane of broadcast)
	vaddsd	%xmm4, %xmm5, %xmm5
	vmovsd	%xmm5, (%rdx,%r11,8)	# x2[j] += A[i][j] * y_2[i]
	incq	%r11
	jmp	.Lscalar

	# x1[i] += dot product; advance to next row
.Lstore:
	vmovsd	(%rsi,%r10,8), %xmm4
	vaddsd	%xmm2, %xmm4, %xmm4
	vmovsd	%xmm4, (%rsi,%r10,8)
	leaq	(%r9,%rdi,8), %r9	# next row of A
	incq	%r10
	cmpq	%rdi, %r10
	jl	.Lrow

.Ldone:
	vzeroupper
	ret

	.size	mvt, .-mvt
	.section	.note.GNU-stack,"",@progbits
