	.text
	.globl	trmm
	.type	trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
#
#   rdi = m   (A is m x m, B is m x n)
#   rsi = n
#   xmm0 = alpha
#   rdx = A   (row-major, unit lower triangular: diag implied 1,
#              only entries A[k*m+i] with k > i are read)
#   rcx = B   (row-major m x n, overwritten with the result)
#
# Computes B = alpha * A^T * B, i.e.
#
#   result_row(i) = alpha * ( B_row(i) + sum_{k=i+1}^{m-1} A[k*m+i] * B_row(k) )
#
# Because (A^T)(i,k) is nonzero only for k >= i, row i of the result depends
# only on rows i..m-1 of the input B.  Producing rows in the order
# i = 0,1,...,m-1 therefore lets us work fully in place: when row i is
# written, every row it reads (k > i) is still original data.
#
# Columns j are vectorized 16 / 8 / 4 / 1 at a time with AVX.
# SSE2 + AVX only -- no FMA, no AVX-512.
#
# Register map inside the row loop:
#   rdi = m          rsi = n
#   r8  = n*8        (B row stride, bytes)
#   r9  = m*8        (A row stride, bytes)
#   r10 = i          r11 = &B[i*n]
#   r12 = &A[(i+1)*m + i]   (start of strictly-lower part of column i)
#   r13 = m-1-i      (number of accumulation terms)
#   rbx = j   r14 = column-block limit   r15 = &B[i*n+j]
#   rdx = A walker   rcx = B walker   rax = k counter
#   ymm15 = broadcast alpha
#
# No stack memory is used for spills (the previous version aliased the
# saved-r12 slot via -16(%rbp), clobbering a callee-saved register).

trmm:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	test	%rdi, %rdi
	jle	.Ldone
	test	%rsi, %rsi
	jle	.Ldone

	vbroadcastsd %xmm0, %ymm15		# alpha in all four lanes

	mov	%rsi, %r8
	shl	$3, %r8				# r8 = n*8
	mov	%rdi, %r9
	shl	$3, %r9				# r9 = m*8

	mov	%rcx, %r11			# r11 = &B[0]
	xor	%r10, %r10			# i = 0

	# r12 = &A[1*m + 0] = A + m*8   (column 0, first strictly-lower entry)
	lea	(%rdx,%r9), %r12

	# r13 = m - 1
	lea	-1(%rdi), %r13

.Lrow_loop:
	xor	%ebx, %ebx			# j = 0

	#===================== 16 columns at a time =====================
	mov	%rsi, %r14
	and	$-16, %r14
	test	%r14, %r14
	je	.Lblk8

.Lj16:
	lea	(%r11,%rbx,8), %r15		# &B[i*n+j]
	vmovupd	  0(%r15), %ymm0
	vmovupd	 32(%r15), %ymm1
	vmovupd	 64(%r15), %ymm2
	vmovupd	 96(%r15), %ymm3

	test	%r13, %r13
	jle	.Lj16_store

	mov	%r12, %rdx			# A: &A[(i+1)*m+i]
	lea	(%r15,%r8), %rcx		# B: &B[(i+1)*n+j]
	mov	%r13, %rax
.Lj16_k:
	vbroadcastsd (%rdx), %ymm4		# A[k*m+i]
	vmovupd	  0(%rcx), %ymm5
	vmovupd	 32(%rcx), %ymm6
	vmovupd	 64(%rcx), %ymm7
	vmovupd	 96(%rcx), %ymm8
	vmulpd	%ymm4, %ymm5, %ymm5
	vmulpd	%ymm4, %ymm6, %ymm6
	vmulpd	%ymm4, %ymm7, %ymm7
	vmulpd	%ymm4, %ymm8, %ymm8
	vaddpd	%ymm5, %ymm0, %ymm0
	vaddpd	%ymm6, %ymm1, %ymm1
	vaddpd	%ymm7, %ymm2, %ymm2
	vaddpd	%ymm8, %ymm3, %ymm3
	add	%r9, %rdx
	add	%r8, %rcx
	dec	%rax
	jne	.Lj16_k

.Lj16_store:
	vmulpd	%ymm15, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm1, %ymm1
	vmulpd	%ymm15, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm3, %ymm3
	vmovupd	%ymm0,   0(%r15)
	vmovupd	%ymm1,  32(%r15)
	vmovupd	%ymm2,  64(%r15)
	vmovupd	%ymm3,  96(%r15)

	add	$16, %rbx
	cmp	%r14, %rbx
	jb	.Lj16

.Lblk8:
	#===================== 8 columns =====================
	mov	%rsi, %r14
	and	$-8, %r14
	cmp	%r14, %rbx
	jae	.Lblk4

	lea	(%r11,%rbx,8), %r15
	vmovupd	  0(%r15), %ymm0
	vmovupd	 32(%r15), %ymm1

	test	%r13, %r13
	jle	.Lj8_store

	mov	%r12, %rdx
	lea	(%r15,%r8), %rcx
	mov	%r13, %rax
.Lj8_k:
	vbroadcastsd (%rdx), %ymm4
	vmovupd	  0(%rcx), %ymm5
	vmovupd	 32(%rcx), %ymm6
	vmulpd	%ymm4, %ymm5, %ymm5
	vmulpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm5, %ymm0, %ymm0
	vaddpd	%ymm6, %ymm1, %ymm1
	add	%r9, %rdx
	add	%r8, %rcx
	dec	%rax
	jne	.Lj8_k

.Lj8_store:
	vmulpd	%ymm15, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm1, %ymm1
	vmovupd	%ymm0,   0(%r15)
	vmovupd	%ymm1,  32(%r15)
	add	$8, %rbx

.Lblk4:
	#===================== 4 columns =====================
	mov	%rsi, %r14
	and	$-4, %r14
	cmp	%r14, %rbx
	jae	.Lblk1

.Lj4:
	lea	(%r11,%rbx,8), %r15
	vmovupd	  0(%r15), %ymm0

	test	%r13, %r13
	jle	.Lj4_store

	mov	%r12, %rdx
	lea	(%r15,%r8), %rcx
	mov	%r13, %rax
.Lj4_k:
	vbroadcastsd (%rdx), %ymm4
	vmovupd	  0(%rcx), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	add	%r9, %rdx
	add	%r8, %rcx
	dec	%rax
	jne	.Lj4_k

.Lj4_store:
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0,   0(%r15)
	add	$4, %rbx
	cmp	%r14, %rbx
	jb	.Lj4

.Lblk1:
	#===================== leftover scalar columns =====================
	cmp	%rsi, %rbx
	jae	.Lrow_next

.Lj1:
	lea	(%r11,%rbx,8), %r15
	vmovsd	(%r15), %xmm0

	test	%r13, %r13
	jle	.Lj1_store

	mov	%r12, %rdx
	lea	(%r15,%r8), %rcx
	mov	%r13, %rax
.Lj1_k:
	vmovsd	(%rdx), %xmm4
	vmovsd	(%rcx), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm0, %xmm0
	add	%r9, %rdx
	add	%r8, %rcx
	dec	%rax
	jne	.Lj1_k

.Lj1_store:
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r15)
	inc	%rbx
	cmp	%rsi, %rbx
	jb	.Lj1

.Lrow_next:
	add	%r8, %r11			# next row of B
	# &A[(i+2)*m + (i+1)] = &A[(i+1)*m + i] + m*8 + 8
	lea	8(%r12,%r9), %r12
	dec	%r13				# m-1-(i+1)
	inc	%r10				# i++
	cmp	%rdi, %r10
	jb	.Lrow_loop

.Ldone:
	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
