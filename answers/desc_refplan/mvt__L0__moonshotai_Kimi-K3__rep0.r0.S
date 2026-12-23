	.text
	.globl	mvt
	.type	mvt, @function

# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
# System V arguments:
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Register use inside:
#   r9  = pointer to current row of A (advances by 8*n per row)
#   r10 = i (row index)
#   r11 = j (column index)
#   rax = n & -4 (vectorized column count)
#   ymm2 = dot product accumulator for x1[i]
#   ymm3 = y_2[i] broadcast to all four lanes
#   ymm4, ymm5 = temporaries
# Only caller-saved registers are used.

mvt:
	movq	%rdi, %rax
	andq	$-4, %rax			# rax = n & -4
	xorl	%r10d, %r10d			# i = 0
	testq	%rdi, %rdi
	jle	.Ldone

.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2		# sum for x1[i]
	vbroadcastsd (%r8,%r10,8), %ymm3	# y_2[i] in all lanes

	xorl	%r11d, %r11d			# j = 0
	cmpq	%r11, %rax
	jle	.Lreduce			# n < 4: scalar only

# --- vector part: process columns in groups of 4 ---
.Lvec_loop:
	vmovupd	(%r9,%r11,8), %ymm4		# A[i][j..j+3]
	vmulpd	(%rcx,%r11,8), %ymm4, %ymm5	# A[i][j..] * y_1[j..]
	vaddpd	%ymm5, %ymm2, %ymm2		# accumulate into dot product
	vmulpd	%ymm3, %ymm4, %ymm4		# A[i][j..] * y_2[i]
	vaddpd	(%rdx,%r11,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%rdx,%r11,8)		# x2[j..] += A[i][j..] * y_2[i]
	addq	$4, %r11
	cmpq	%r11, %rax
	jg	.Lvec_loop

# --- reduce ymm2 to one scalar in xmm2 ---
.Lreduce:
	vextractf128 $1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	cmpq	%r11, %rdi
	jle	.Lstore_x1			# no tail columns

# --- scalar part: remaining tail columns ---
.Lscalar_loop:
	vmovsd	(%r9,%r11,8), %xmm4		# A[i][j]
	vmulsd	(%rcx,%r11,8), %xmm4, %xmm5	# A[i][j] * y_1[j]
	vaddsd	%xmm5, %xmm2, %xmm2		# accumulate into dot product
	vmulsd	%xmm3, %xmm4, %xmm4		# A[i][j] * y_2[i]
	vaddsd	(%rdx,%r11,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%rdx,%r11,8)		# x2[j] += A[i][j] * y_2[i]
	addq	$1, %r11
	cmpq	%r11, %rdi
	jg	.Lscalar_loop

.Lstore_x1:
	vaddsd	(%rsi,%r10,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rsi,%r10,8)		# x1[i] += sum

	leaq	(%r9,%rdi,8), %r9		# advance to next row of A
	addq	$1, %r10
	cmpq	%r10, %rdi
	jg	.Lrow_loop

.Ldone:
	vzeroupper
	ret

	.size	mvt, .-mvt
	.section	.note.GNU-stack,"",@progbits
