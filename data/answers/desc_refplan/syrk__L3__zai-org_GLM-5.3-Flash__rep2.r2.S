# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Computes C = beta*C + alpha * A * A^T, but only for the lower triangle of C
# (j <= i, diagonal included). C: n x n, A: n x m, both row-major.
# GNU assembler, AT&T syntax, System V x86-64.

	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	push	%rbx

	# System V inputs:
	#   n     -> rdi
	#   m     -> rsi
	#   alpha -> xmm0
	#   beta  -> xmm1
	#   C     -> rdx
	#   A     -> rcx

	mov	%rsi, %rbx		# rbx = m & -4  (vector-part length)
	and	$-4, %rbx

	mov	%rdx, %r9		# r9 = current row of C
	mov	%rcx, %r8		# r8 = current row i of A
	xor	%rdx, %rdx		# rdx = row index i (rdx reused after C saved)

.row_loop:
	cmp	%rdi, %rdx		# i < n ?
	jae	.done

	# inner loop over j = 0 .. i (inclusive: lower triangle + diagonal)
	mov	%rcx, %r10		# r10 = row j of A, restart at A each row i
	xor	%r11, %r11		# r11 = j

.col_loop:
	# dot product d = sum_k A[i][k] * A[j][k]

	vxorpd	%ymm2, %ymm2, %ymm2	# ymm2 = vector accumulator
	xor	%rax, %rax		# rax = k

.vloop:
	cmp	%rbx, %rax		# k < (m & -4) ?
	jae	.vdone
	vmovups	(%r8,%rax,8), %ymm4	# A[i][k..k+3]
	vmovups	(%r10,%rax,8), %ymm3	# A[j][k..k+3]
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	add	$4, %rax
	jmp	.vloop

.vdone:
	# reduce the four lanes of ymm2 to a scalar in xmm2 (lane 0)
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2	# lane0 = s0+s2, lane1 = s1+s3
	vhaddpd	%xmm2, %xmm2, %xmm2	# lane0 = total sum

	# scalar tail for the remaining m % 4 elements
.stail:
	cmp	%rsi, %rax		# k < m ?
	jae	.sdone
	vmovsd	(%r10,%rax,8), %xmm3
	vmulsd	(%r8,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	inc	%rax
	jmp	.stail

.sdone:
	# C[i][j] = beta * C[i][j] + alpha * d
	vmulsd	%xmm0, %xmm2, %xmm2		# alpha * d
	vmulsd	(%r9,%r11,8), %xmm1, %xmm3	# beta * C[i][j]
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r9,%r11,8)

	# advance row j of A by 8*m
	lea	(%r10,%rsi,8), %r10
	inc	%r11
	cmp	%rdx, %r11		# j <= i ?
	jle	.col_loop

	# advance row i of A by 8*m, row of C by 8*n, i++
	lea	(%r8,%rsi,8), %r8
	lea	(%r9,%rdi,8), %r9
	inc	%rdx
	jmp	.row_loop

.done:
	pop	%rbx
	vzeroupper
	ret
	.size	syrk, .-syrk
