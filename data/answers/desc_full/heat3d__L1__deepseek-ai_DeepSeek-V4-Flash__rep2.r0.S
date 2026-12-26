	.text
	.globl heat3d
	.type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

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

	# compute n^2
	mov	%rbp, %rax
	imul	%rbp, %rax
	mov	%rax, %r14		# n^2

	# loop over tsteps
	mov	%rdi, %r15
	xor	%ebx, %ebx
.Ltloop:
	cmp	%r15, %rbx
	jge	.Ldone

	# --- first inner loop: compute B from A ---
	# for i = 1 .. n-2
	mov	$1, %r8
.Liloop1:
	cmp	%rbp, %r8
	jge	.Liend1
	# for j = 1 .. n-2
	mov	$1, %r9
.Ljloop1:
	cmp	%rbp, %r9
	jge	.Ljend1
	# base offset for (i,j,0)
	mov	%r8, %rax
	imul	%r14, %rax		# i*n^2
	mov	%r9, %rcx
	imul	%rbp, %rcx		# j*n
	add	%rcx, %rax
	leaq	(%r12,%rax,8), %r10	# &A[i][j][0]
	leaq	(%r13,%rax,8), %r11	# &B[i][j][0]

	# for k = 1 .. n-2, vectorized with AVX2 (4 doubles per iteration)
	mov	$1, %rdx
.Lkloop1:
	cmp	%rbp, %rdx
	jge	.Lkend1
	# check if we can do 4 at once (k+3 < n-1)
	lea	3(%rdx), %rax
	cmp	%rbp, %rax
	jg	.Lkscalar1

	# load A[i][j][k] etc.
	vmovupd	(%r10,%rdx,8), %ymm0		# A[k]
	vmovupd	4(%r10,%rdx,8), %ymm1		# A[k+1] (not used directly)
	vmovupd	-8(%r10,%rdx,8), %ymm2		# A[k-1]
	vmovupd	8(%r10,%rdx,8), %ymm3		# A[k+2] (not used directly)

	# we need A[k-1], A[k], A[k+1] -> we have 0,2,? We'll load properly:
	vmovupd	-8(%r10,%rdx,8), %ymm2		# A[k-1]
	vmovupd	(%r10,%rdx,8), %ymm0		# A[k]
	vmovupd	8(%r10,%rdx,8), %ymm3		# A[k+1]

	# compute laplacian for i-1, i+1 along i dimension
	# A[i-1][j][k] and A[i+1][j][k] are at distance n^2
	# We do not have them loaded yet; we'll handle separately (scalar)
	# For simplicity, we do scalar for i dimension (since it's not contiguous)
	# So we fall back to scalar computations for each k.

	# We'll do scalar for this k and continue loop
.Lkscalar1:
	# scalar computation for one k
	mov	%rdx, %rax
	imul	$8, %rax, %rax
	mov	(%r10,%rax), %xmm0		# A[i][j][k]

	# A[i+1][j][k]
	mov	%r14, %rcx
	imul	$8, %rcx, %rcx
	mov	(%r10,%rcx,%rax), %xmm1	# A[i+1][j][k]
	# A[i-1][j][k]
	sub	%rcx, %rax
	mov	(%r10,%rax), %xmm2		# A[i-1][j][k]
	add	%rcx, %rax			# restore

	# A[i][j+1][k] (offset n doubles)
	mov	%rbp, %rcx
	imul	$8, %rcx, %rcx
	mov	(%r10,%rcx,%rax), %xmm3
	# A[i][j-1][k]
	sub	%rcx, %rax
	mov	(%r10,%rax), %xmm4
	add	%rcx, %rax

	# A[i][j][k+1] (offset 1 double)
	mov	8(%r10,%rax), %xmm5
	mov	-8(%r10,%rax), %xmm6

	# compute expression
	# B = A + 0.125*(A[i+1]-2A + A[i-1]) + 0.125*(A[j+1]-2A + A[j-1]) + 0.125*(A[k+1]-2A + A[k-1])
	# = A + 0.125*(sum of six neighbors - 6A)
	vmovsd	%xmm0, %xmm7
	vaddsd	%xmm1, %xmm7, %xmm7
	vaddsd	%xmm2, %xmm7, %xmm7
	vaddsd	%xmm3, %xmm7, %xmm7
	vaddsd	%xmm4, %xmm7, %xmm7
	vaddsd	%xmm5, %xmm7, %xmm7
	vaddsd	%xmm6, %xmm7, %xmm7	# sum of neighbors
	vsubsd	%xmm0, %xmm7, %xmm7	# sum - A (since -6A + A = -5A? Wait, careful:

	# Actually formula: A + 0.125*(neighbors_sum - 6A)
	# = A + 0.125*neighbors_sum - 0.75*A = 0.25*A + 0.125*neighbors_sum
	# Let's do: neighbor_sum - 6*A, then *0.125, then add A
	# We have neighbor_sum in xmm7 and A in xmm0
	vmulsd	$6, %xmm0, %xmm1		# 6*A
	vsubsd	%xmm1, %xmm7, %xmm7		# neighbors_sum - 6A
	vmulsd	$0.125, %xmm7, %xmm7
	vaddsd	%xmm0, %xmm7, %xmm7		# result
	# store to B
	mov	%rdx, %rax
	imul	$8, %rax, %rax
	vmovsd	%xmm7, (%r11,%rax)

	inc	%rdx
	jmp	.Lkloop1
.Lkend1:
	inc	%r9
	jmp	.Ljloop1
.Ljend1:
	inc	%r8
	jmp	.Liloop1
.Liend1:

	# --- second inner loop: compute A from B (swap A and B) ---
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
	mov	(%r10,%rax), %xmm0		# B[i][j][k]

	# B[i+1][j][k]
	mov	%r14, %rcx
	imul	$8, %rcx, %rcx
	mov	(%r10,%rcx,%rax), %xmm1
	sub	%rcx, %rax
	mov	(%r10,%rax), %xmm2
	add	%rcx, %rax

	mov	%rbp, %rcx
	imul	$8, %rcx, %rcx
	mov	(%r10,%rcx,%rax), %xmm3
	sub	%rcx, %rax
	mov	(%r10,%rax), %xmm4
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
	vmulsd	$0.125, %xmm7, %xmm7
	vaddsd	%xmm0, %xmm7, %xmm7
	vmovsd	%xmm7, (%r11,%rax)

	inc	%rdx
	jmp	.Lkloop2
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
