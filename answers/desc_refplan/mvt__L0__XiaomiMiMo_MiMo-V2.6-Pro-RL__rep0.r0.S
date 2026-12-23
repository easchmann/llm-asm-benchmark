# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A);
#
# System V AMD64:  rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# One pass over A row by row performs both computations:
#   x1[i] += sum_j A[i][j] * y_1[j]        (dot product of row i with y_1)
#   x2[j] += A[i][j] * y_2[i]              (accumulated over i = 0..n-1,
#                                           i.e. exactly the second loop)
#
# Only caller-saved registers are used, so no prologue/epilogue is needed
# apart from vzeroupper.

	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n & ~3 : vectorized column bound
	xorl	%r10d, %r10d		# r10 = i = 0

.Lrow:
	cmpq	%rdi, %r10
	jge	.Ldone			# all rows done

	# ----- start of row i --------------------------------------------
	vxorpd	%ymm2, %ymm2, %ymm2			# dot product accumulator
	vbroadcastsd (%r8, %r10, 8), %ymm3		# y_2[i] in every lane
	xorl	%r11d, %r11d				# r11 = j = 0

	# ----- vector part: 4 columns at a time -------------------------
.Lvec:
	cmpq	%rax, %r11
	jge	.Lvecend

	vmovupd	(%r9, %r11, 8), %ymm4		# A[i][j .. j+3]
	vmovupd	(%rcx, %r11, 8), %ymm5		# y_1[j .. j+3]
	vmulpd	%ymm4, %ymm5, %ymm5		# A * y_1
	vaddpd	%ymm5, %ymm2, %ymm2		# accumulate toward x1[i]

	vmulpd	%ymm3, %ymm4, %ymm4		# A * y_2[i]
	vmovupd	(%rdx, %r11, 8), %ymm5		# x2[j .. j+3]
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm5, (%rdx, %r11, 8)		# x2[j .. j+3] += A * y_2[i]

	addq	$4, %r11
	jmp	.Lvec

.Lvecend:
	# horizontal reduction of ymm2 into xmm5[0]
	vextractf128	$1, %ymm2, %xmm5		# xmm5 = high words of ymm2
	vaddpd	%ymm2, %xmm5, %xmm5			# [a0+a2 , a1+a3]
	vshufpd	$1, %xmm5, %xmm5, %xmm4			# swap the two doubles
	vaddsd	%xmm4, %xmm5, %xmm5			# xmm5[0] = total sum

	# ----- scalar tail columns --------------------------------------
.Lsca:
	cmpq	%rdi, %r11
	jge	.Lrowend

	vmovsd	(%r9, %r11, 8), %xmm4		# A[i][j]
	vmulsd	(%rcx, %r11, 8), %xmm4, %xmm6	# A[i][j] * y_1[j]
	vaddsd	%xmm6, %xmm5, %xmm5		# sum += ...

	vmulsd	(%r8, %r10, 8), %xmm4, %xmm6	# A[i][j] * y_2[i]
	vaddsd	(%rdx, %r11, 8), %xmm6, %xmm6	# x2[j] + ...
	vmovsd	%xmm6, (%rdx, %r11, 8)		# x2[j] += A[i][j] * y_2[i]

	addq	$1, %r11
	jmp	.Lsca

	# ----- end of row i ---------------------------------------------
.Lrowend:
	vaddsd	(%rsi, %r10, 8), %xmm5, %xmm5	# x1[i] + sum
	vmovsd	%xmm5, (%rsi, %r10, 8)

	leaq	(%r9, %rdi, 8), %r9		# advance A by 8*n bytes (next row)
	incq	%r10
	jmp	.Lrow

.Ldone:
	vzeroupper
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
