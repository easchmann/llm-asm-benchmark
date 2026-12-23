# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes B = alpha * A^T * B, where A is an m x m unit lower triangular
# matrix (only strictly lower entries A[k][i], k > i, are read) and B is an
# m x n matrix, both row-major. B is overwritten in place.
#
# Row i of the result is:  alpha * ( B[i][:] + sum_{k>i} A[k][i] * B[k][:] ).
# Rows are processed in increasing i; row i only depends on rows k > i,
# which have not been modified yet, so the update can be done in place.
#
# Registers (System V): rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B.
# Internal: r9=i (row index), r8=&B[i][0], r10=&B[k][0], r11=k,
#           rax=&A[k][i], rbx=j (element index), r12=n & -4,
#           rcx=8*n (row stride), ymm0=alpha broadcast, ymm2=A[k][i] broadcast,
#           ymm3/ymm4 temporaries.

	.text
	.globl trmm
trmm:
	push	%rbx
	push	%r12

	mov	%rcx, %r8		# r8 = B (row i = 0)
	mov	%rsi, %rcx
	shl	$3, %rcx		# rcx = 8*n (row stride in bytes)
	mov	%rsi, %r12
	and	$-4, %r12		# r12 = n rounded down to multiple of 4
	movq	%xmm0, %rax
	vbroadcastsd %xmm0, %ymm0	# ymm0 = alpha in all lanes (low lane = alpha)
	movq	%rax, %xmm0		# xmm0 low lane still holds alpha for scalar ops
	xor	%r9d, %r9d		# i = 0

.Li_loop:
	cmp	%rdi, %r9
	jge	.Ldone
	# rax = &A[i+1][i] = A + 8*((i+1)*m + i)
	mov	%r9, %rax
	imul	%rdi, %rax
	add	%r9, %rax
	add	%rdi, %rax
	shl	$3, %rax
	add	%rdx, %rax
	# r10 = &B[i+1][0]; k = i + 1   (r10 must point at row k = i+1,
	# not row i, so it starts one stride past r8)
	mov	%r8, %r10
	add	%rcx, %r10
	mov	%r9, %r11
	inc	%r11

.Lk_loop:
	cmp	%rdi, %r11
	jge	.Lk_done
	vbroadcastsd (%rax), %ymm2	# ymm2 = A[k][i]
	xor	%ebx, %ebx		# j = 0 (element index)

.Lvec_loop:
	cmp	%r12, %rbx		# vector part: 4 doubles at a time
	jae	.Lvec_done
	vmovups	(%r8,%rbx,8), %ymm3	# B[i][j..j+3]
	vmovups	(%r10,%rbx,8), %ymm4	# B[k][j..j+3]
	vmulpd	%ymm2, %ymm4, %ymm4	# B[k][j..j+3] * A[k][i]
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovups	%ymm3, (%r8,%rbx,8)
	add	$4, %rbx
	jmp	.Lvec_loop
.Lvec_done:

.Lscl_loop:
	cmp	%rsi, %rbx		# scalar tail: j < n
	jae	.Lscl_done
	vmovsd	(%r10,%rbx,8), %xmm4	# B[k][j]
	vmulsd	%xmm2, %xmm4, %xmm4	# * A[k][i]
	vmovsd	(%r8,%rbx,8), %xmm3	# B[i][j]
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rbx,8)
	inc	%rbx
	jmp	.Lscl_loop
.Lscl_done:

	lea	(%rax,%rdi,8), %rax	# &A[k][i] += 8*m  (next k, same column i)
	add	%rcx, %r10		# &B[k][0] += 8*n
	inc	%r11
	jmp	.Lk_loop
.Lk_done:

	# Scale row i by alpha (the unit-diagonal term contributes 1 * B[i][:]).
	xor	%ebx, %ebx		# j = 0

.Lsvec_loop:
	cmp	%r12, %rbx
	jae	.Lsvec_done
	vmovups	(%r8,%rbx,8), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3
	vmovups	%ymm3, (%r8,%rbx,8)
	add	$4, %rbx
	jmp	.Lsvec_loop
.Lsvec_done:

.Lsscl_loop:
	cmp	%rsi, %rbx
	jae	.Lsscl_done
	vmovsd	(%r8,%rbx,8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rbx,8)
	inc	%rbx
	jmp	.Lsscl_loop
.Lsscl_done:

	add	%rcx, %r8		# next row of B
	inc	%r9
	jmp	.Li_loop

.Ldone:
	pop	%r12
	pop	%rbx
	vzeroupper
	ret
