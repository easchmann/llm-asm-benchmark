# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# Computes:
#   x1[i] += sum_j A[i*n + j] * y_1[j]
#   x2[i] += sum_j A[j*n + i] * y_2[j]
#
# One fused pass over A, row by row (the two writes commute since each
# is a pure accumulation of A[i][j] * y_2[i] for every row i).

	.text
	.globl	mvt
	.type	mvt, @function
	.p2align 4
mvt:
	# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
	mov	%rdi, %rax		# rax = n & -4  (vector length limit)
	and	$-4, %rax
	xor	%r10, %r10		# r10 = i (row index)

.Louter:
	vxorps	%ymm2, %ymm2, %ymm2	# ymm2 = 0, accumulates row dot product
	vbroadcastss	(%r8,%r10,8), %ymm3	# ymm3 = y_2[i] broadcast

	xor	%r11, %r11		# r11 = j

.Lvec:
	cmp	%rax, %r11
	jae	.Lred
	vmovups	(%r9,%r11,8), %ymm0	# ymm0 = A[i][j..j+3]
	vmovups	(%rcx,%r11,8), %ymm4	# ymm4 = y_1[j..j+3]
	vmulps	%ymm0, %ymm4, %ymm4	# A * y_1
	vaddps	%ymm4, %ymm2, %ymm2	# accumulate dot product
	vmovups	(%rdx,%r11,8), %ymm1	# ymm1 = x2[j..j+3]
	vmulps	%ymm0, %ymm3, %ymm5	# A * y_2[i]
	vaddps	%ymm5, %ymm1, %ymm1
	vmovups	%ymm1, (%rdx,%r11,8)	# x2[j..j+3] += A * y_2[i]
	add	$4, %r11
	jmp	.Lvec

.Lred:
	# horizontal sum of the four lanes of ymm2 into xmm1 lane 0
	vextractf128	$1, %ymm2, %xmm1
	vaddps	%xmm2, %xmm1, %xmm1
	vhaddps	%xmm1, %xmm1, %xmm1
	vhaddps	%xmm1, %xmm1, %xmm1

.Lscal:
	cmp	%rdi, %r11
	jae	.Ldone
	vmovsd	(%r9,%r11,8), %xmm5	# xmm5 = A[i][j]
	vmulsd	(%rcx,%r11,8), %xmm5, %xmm4	# xmm4 = A[i][j] * y_1[j]
	vaddsd	%xmm4, %xmm1, %xmm1	# accumulate dot product
	vmulsd	%xmm3, %xmm5, %xmm5	# xmm5 = A[i][j] * y_2[i]
	vaddsd	(%rdx,%r11,8), %xmm5, %xmm5
	vmovsd	%xmm5, (%rdx,%r11,8)	# x2[j] += A[i][j] * y_2[i]
	inc	%r11
	jmp	.Lscal

.Ldone:
	vaddsd	(%rsi,%r10,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi,%r10,8)	# x1[i] += sum

	inc	%r10
	lea	(%r9,%rdi,8), %r9	# advance row pointer by 8*n bytes
	cmp	%rdi, %r10
	jb	.Louter

	vzeroupper
	ret
	.size	mvt, .-mvt
	.section	.note.GNU-stack,"",@progbits
