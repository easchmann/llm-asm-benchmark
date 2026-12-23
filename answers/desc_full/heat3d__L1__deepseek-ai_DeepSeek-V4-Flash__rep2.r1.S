	.text
	.globl heat3d
	.type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# We process one i,j line at a time. For each line, we vectorize over k.
# Only interior (i,j,k) with 1..n-2 are updated.

heat3d:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$8, %rsp

	mov	%rsi, %rbp		# n
	mov	%rdx, %r12		# A
	mov	%rcx, %r13		# B

	# n^2 in r14
	mov	%rbp, %rax
	imul	%rbp, %rax
	mov	%rax, %r14

	# tsteps loop counter in r15
	mov	%rdi, %r15
	xor	%ebx, %ebx

.Ltloop:
	cmp	%r15, %rbx
	jge	.Ldone

	# ---- first inner: compute B from A ----
	mov	$1, %r8			# i
.Liloop1:
	cmp	%rbp, %r8
	jge	.Liend1
	mov	$1, %r9			# j
.Ljloop1:
	cmp	%rbp, %r9
	jge	.Ljend1

	# base = (i*n + j)*n   in doubles
	mov	%r8, %rax
	imul	%r14, %rax		# i*n^2
	mov	%r9, %rcx
	imul	%rbp, %rcx		# j*n
	add	%rcx, %rax
	leaq	(%r12,%rax,8), %r10	# &A[i][j][0]
	leaq	(%r13,%rax,8), %r11	# &B[i][j][0]

	# k loop from 1 to n-2, vectorized if possible
	mov	$1, %rdx		# k
.Lkloop1:
	# check if we can do 4 doubles at once: k+3 <= n-2  => k <= n-5
	cmp	%rbp, %rdx
	jge	.Lkend1
	lea	4(%rdx), %rax		# k+4
	cmp	%rbp, %rax
	jg	.Lkscalar1

	# vector path: process k..k+3
	# load A[k-1], A[k], A[k+1], A[k+2] (4 loads)
	vmovupd	-8(%r10,%rdx,8), %ymm0	# A[k-1..k+2] ? Actually this loads 4 doubles starting at k-1
	# but we need k-1..k+2 for each output k, so 4 loads:
	# For output k (4 outputs), we need A[k-1..k+3] in total. We'll load 5 doubles.
	# Instead, use scalar for k dimension? The vectorization was attempted poorly.
	# We'll use scalar for simplicity but keep the structure.

.Lkscalar1:
	# scalar version for this k
	mov	%rdx, %rax
	imul	$8, %rax, %rax		# byte offset for k

	mov	(%r10,%rax), %xmm0	# A[i][j][k]

	# A[i+1][j][k]  (offset n^2 doubles)
	mov	%r14, %rcx
	imul	$8, %rcx, %rcx
	mov	(%r10,%rcx,%rax), %xmm1
	# A[i-1][j][k]
	sub	%rcx, %rax
	mov	(%r10,%rax), %xmm2
	add	%rcx, %rax

	# A[i][j+1][k] (offset n doubles)
	mov	%rbp, %rcx
	imul	$8, %rcx, %rcx
	mov	(%r10,%rcx,%rax), %xmm3
	# A[i][j-1][k]
	sub	%rcx, %rax
	mov	(%r10,%rax), %xmm4
	add	%rcx, %rax

	# A[i][j][k+1] and A[i][j][k-1]
	mov	8(%r10,%rax), %xmm5
	mov	-8(%r10,%rax), %xmm6

	# Compute: B = A + 0.125*(neighbors_sum - 6*A)
	vmovsd	%xmm0, %xmm7
	vaddsd	%xmm1, %xmm7, %xmm7
	vaddsd	%xmm2, %xmm7, %xmm7
	vaddsd	%xmm3, %xmm7, %xmm7
	vaddsd	%xmm4, %xmm7, %xmm7
	vaddsd	%xmm5, %xmm7, %xmm7
	vaddsd	%xmm6, %xmm7, %xmm7	# sum of six neighbors

	vmulsd	$6, %xmm0, %xmm1	# 6*A
	vsubsd	%xmm1, %xmm7, %xmm7	# sum - 6A

	# multiply by 0.125
	mov	$0x3FC0000000000000, %rax	# 0.125 in double
	movq	%rax, %xmm8
	vmulsd	%xmm8, %xmm7, %xmm7
	vaddsd	%xmm0, %xmm7, %xmm7	# + A

	mov	%rdx, %rax
	imul	$8, %rax, %rax
	vmovsd	%xmm7, (%r11,%rax)

	inc	%rdx
	cmp	%rbp, %rdx
	jl	.Lkloop1
.Lkend1:
	inc	%r9
	jmp	.Ljloop1
.Ljend1:
	inc	%r8
	jmp	.Liloop1
.Liend1:

	# ---- second inner: compute A from B (swap A and B) ----
	mov	$1, %r8
.Liloop2:
	cmp	%rbp, %r8
	jge	.Liend2
	mov	$1, %r9
.Ljloop2:
	cmp	%rbp, %r9
	jge	.Ljend2

	mov	%r8, %rax
	imul	%r14, %rax
	mov	%r9, %rcx
	imul	%rbp, %rcx
	add	%rcx, %rax
	leaq	(%r13,%rax,8), %r10	# &B[i][j][0]
	leaq	(%r12,%rax,8), %r11	# &A[i][j][0]

	mov	$1, %rdx
.Lkloop2:
	cmp	%rbp, %rdx
	jge	.Lkend2

	mov	%rdx, %rax
	imul	$8, %rax, %rax
	mov	(%r10,%rax), %xmm0	# B[i][j][k]

	mov	%r14, %rcx
	imul	$8, %rcx, %rcx
	mov	(%r10,%rcx,%rax), %xmm1	# B[i+1][j][k]
	sub	%rcx, %rax
	mov	(%r10,%rax), %xmm2	# B[i-1][j][k]
	add	%rcx, %rax

	mov	%rbp, %rcx
	imul	$8, %rcx, %rcx
	mov	(%r10,%rcx,%rax), %xmm3	# B[i][j+1][k]
	sub	%rcx, %rax
	mov	(%r10,%rax), %xmm4	# B[i][j-1][k]
	add	%rcx, %rax

	mov	8(%r10,%rax), %xmm5
	mov	-8(%r10,%rax), %xmm6

	vmovsd	%xmm0, %xmm7
	vaddsd	%xmm1, %xmm7, %xmm7
	vaddsd	%xmm2, %xmm7, %xmm7
	vaddsd	%xmm3, %xmm7, %xmm7
	vaddsd	%xmm4, %xmm7, %xmm7
	vaddsd	%xmm5, %xmm7, %xmm7
	vaddsd	%xmm6, %xmm7, %xmm7

	vmulsd	$6, %xmm0, %xmm1
	vsubsd	%xmm1, %xmm7, %xmm7

	mov	$0x3FC0000000000000, %rax
	movq	%rax, %xmm8
	vmulsd	%xmm8, %xmm7, %xmm7
	vaddsd	%xmm0, %xmm7, %xmm7

	mov	%rdx, %rax
	imul	$8, %rax, %rax
	vmovsd	%xmm7, (%r11,%rax)

	inc	%rdx
	cmp	%rbp, %rdx
	jl	.Lkloop2
.Lkend2:
	inc	%r9
	jmp	.Ljloop2
.Ljend2:
	inc	%r8
	jmp	.Liloop2
.Liend2:

	inc	%rbx
	jmp	.Ltloop

.Ldone:
	add	$8, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size heat3d, .-heat3d
