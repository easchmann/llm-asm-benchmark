# void trmm(long m, long n, double alpha, const double *A, double *B)
# B = alpha * A^T * B, A unit lower triangular, row-major.
#
# ABI (System V): m = rdi, n = rsi, alpha = xmm0 (double), A = rdx, B = rcx.
#
# Result row i of B is:  alpha * ( B[i][:] + sum_{k > i} A[k][i] * B[k][:] )
# Rows are processed in increasing i: row i only reads rows k > i, which have
# not been scaled yet, so the computation can be done in place. The diagonal
# of A is implicitly 1 and entries (k,i) with k <= i are never read.

	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	push	%rbx
	push	%r12

	# r12 = n & -4   (length of the 4-wide vector part of each row)
	mov	%rsi, %r12
	and	$-4, %r12

	# ymm0 = alpha broadcast (low lane of xmm0 still holds alpha for
	# the scalar loops)
	vbroadcastsd	%xmm0, %ymm0

	# r8 = B + 8*n*i  (row i of B)
	mov	%rcx, %r8
	xor	%r9d, %r9d			# i = 0

.Lrow_loop:
	cmp	%rdi, %r9			# i < m ?
	jge	.Ldone

	# r11 = k = i+1
	lea	1(%r9), %r11
	# rax = &A[i+1][i] = A + 8*((i+1)*m + i), advances by 8*m per k
	mov	%r11, %rax
	imul	%rdi, %rax			# (i+1)*m
	add	%r9, %rax			# (i+1)*m + i
	lea	(%rdx,%rax,8), %rax
	# r10 = row k of B = B + 8*n*(i+1) = row i + 8*n, advances by 8*n per k
	lea	(%r8,%rsi,8), %r10

.Lk_loop:
	cmp	%rdi, %r11			# k < m ?
	jge	.Lk_done

	# ymm2 = A[k][i] broadcast
	vbroadcastsd	(%rax), %ymm2

	# ---- vector part: j = 0 .. n&-4 step 4 ----
	xor	%ebx, %ebx
.Lvec_loop:
	cmp	%r12, %rbx
	jge	.Lscalar_loop
	vmovupd	(%r8,%rbx,8), %ymm3		# B[i][j..j+3]
	vmulpd	(%r10,%rbx,8), %ymm2, %ymm4	# A[k][i] * B[k][j..j+3]
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)
	add	$4, %rbx
	jmp	.Lvec_loop

	# ---- scalar part: j = n&-4 .. n-1 ----
.Lscalar_loop:
	cmp	%rsi, %rbx
	jge	.Lk_next
	vmovsd	(%r8,%rbx,8), %xmm3		# B[i][j]
	vmulsd	(%r10,%rbx,8), %xmm2, %xmm4	# A[k][i] * B[k][j]
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rbx,8)
	inc	%rbx
	jmp	.Lscalar_loop

.Lk_next:
	lea	(%rax,%rdi,8), %rax		# &A[k][i] += 8*m
	lea	(%r10,%rsi,8), %r10		# row k ptr += 8*n
	inc	%r11
	jmp	.Lk_loop

.Lk_done:
	# row i complete: scale by alpha
	xor	%ebx, %ebx
.Lscale_vec:
	cmp	%r12, %rbx
	jge	.Lscale_scalar
	vmulpd	(%r8,%rbx,8), %ymm0, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)
	add	$4, %rbx
	jmp	.Lscale_vec

.Lscale_scalar:
	cmp	%rsi, %rbx
	jge	.Lrow_next
	vmulsd	(%r8,%rbx,8), %xmm0, %xmm3
	vmovsd	%xmm3, (%r8,%rbx,8)
	inc	%rbx
	jmp	.Lscale_scalar

.Lrow_next:
	lea	(%r8,%rsi,8), %r8		# row i ptr += 8*n
	inc	%r9
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	pop	%r12
	pop	%rbx
	ret
	.size	trmm, .-trmm
