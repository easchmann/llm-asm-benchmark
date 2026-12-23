# atax: y = A^T (A x), computed via tmp[i] = (A x)[i]
# GNU assembler, AT&T syntax, x86-64 System V
# Uses only SSE2 (no FMA, no AVX-512).
#
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

	.text
	.globl	atax
	.type	atax, @function
	.p2align 4
atax:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	push	%rax			# keep stack alignment

	mov	%rsi, %rbx		# rbx = n
	mov	%rdx, %r12		# r12 = A
	mov	%rcx, %r13		# r13 = x
	mov	%r8,  %r14		# r14 = y
	mov	%r9,  %r15		# r15 = tmp (running pointer)

# ---- zero y[0..n-1] -------------------------------------------------
	pxor	%xmm0, %xmm0
	mov	%rbx, %rax
	shr	$1, %rax		# number of 2-double chunks
	mov	%r14, %rcx
	jz	.Lzeroremain
.Lzeroloop:
	movupd	%xmm0, (%rcx)
	add	$16, %rcx
	dec	%rax
	jnz	.Lzeroloop
.Lzeroremain:
	test	$1, %rbx
	jz	.Lzerodone
	movsd	%xmm0, (%rcx)
.Lzerodone:

# ---- main loop over rows --------------------------------------------
	mov	%r12, %r8		# r8 = current row pointer A + i*n
.Louterloop:
	# ---- tmp[i] = dot(A_row[i], x) ----
	pxor	%xmm3, %xmm3		# accumulator lane 0
	pxor	%xmm4, %xmm4		# accumulator lane 1
	mov	%r8,  %r9		# row running pointer
	mov	%r13, %rsi		# x running pointer
	mov	%rbx, %rax
	shr	$2, %rax		# groups of 4 doubles
	jz	.Ldotpair
	.p2align 4
.Ldot4:
	movupd	(%r9),  %xmm0
	movupd	16(%r9), %xmm2
	movupd	(%rsi),  %xmm1
	movupd	16(%rsi), %xmm5
	mulpd	%xmm1, %xmm0
	mulpd	%xmm5, %xmm2
	addpd	%xmm0, %xmm3
	addpd	%xmm2, %xmm4
	add	$32, %r9
	add	$32, %rsi
	dec	%rax
	jnz	.Ldot4
.Ldotpair:
	test	$2, %rbx
	jz	.Ldotsing
	movupd	(%r9), %xmm0
	movupd	(%rsi), %xmm1
	mulpd	%xmm1, %xmm0
	addpd	%xmm0, %xmm3
	add	$16, %r9
	add	$16, %rsi
.Ldotsing:
	test	$1, %rbx
	jz	.Ldotstore
	movsd	(%r9), %xmm0
	mulsd	(%rsi), %xmm0
	addsd	%xmm0, %xmm3
.Ldotstore:
	addpd	%xmm4, %xmm3		# combine accumulators
	movapd	%xmm3, %xmm0
	unpckhpd %xmm3, %xmm0		# xmm0 = [hi, hi]
	addsd	%xmm3, %xmm0		# low = hi + lo  -> total dot product
	unpcklpd %xmm0, %xmm0		# broadcast total to both lanes
	movsd	%xmm0, (%r15)		# tmp[i]
	add	$8, %r15

	# ---- y[j] += tmp[i] * A_row[i][j] ----
	mov	%r8,  %r9		# row running pointer
	mov	%r14, %rsi		# y running pointer
	mov	%rbx, %rax
	shr	$2, %rax		# groups of 4 doubles
	jz	.Lypair
	.p2align 4
.Ly4:
	movupd	(%rsi),   %xmm1
	movupd	16(%rsi), %xmm2
	movupd	(%r9),    %xmm5
	movupd	16(%r9),  %xmm6
	mulpd	%xmm0, %xmm5
	mulpd	%xmm0, %xmm6
	addpd	%xmm5, %xmm1
	addpd	%xmm6, %xmm2
	movupd	%xmm1, (%rsi)
	movupd	%xmm2, 16(%rsi)
	add	$32, %rsi
	add	$32, %r9
	dec	%rax
	jnz	.Ly4
.Lypair:
	test	$2, %rbx
	jz	.Lysing
	movupd	(%rsi), %xmm1
	movupd	(%r9),  %xmm5
	mulpd	%xmm0, %xmm5
	addpd	%xmm5, %xmm1
	movupd	%xmm1, (%rsi)
	add	$16, %rsi
	add	$16, %r9
.Lysing:
	test	$1, %rbx
	jz	.Lydone
	movsd	(%r9), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	(%rsi), %xmm1
	movsd	%xmm1, (%rsi)
.Lydone:
	lea	(%r8, %rbx, 8), %r8	# advance to next row of A
	dec	%rdi			# remaining rows
	jnz	.Louterloop

	pop	%rax
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	atax, .-atax
	.type	atax, @function
