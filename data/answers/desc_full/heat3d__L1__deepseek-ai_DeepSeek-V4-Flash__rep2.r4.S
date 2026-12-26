	.text
	.globl heat3d
	.type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Uses AVX/AVX2 where possible, falls back to SSE2 for scalar.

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

	# tsteps loop counter in rbx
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

	# base = (i*n + j)*n   in element units
	mov	%r8, %rax
	imul	%r14, %rax		# i*n^2
	mov	%r9, %rcx
	imul	%rbp, %rcx		# j*n
	add	%rcx, %rax		# base element index
	shl	$3, %rax		# multiply by 8 (bytes)
	leaq	(%r12,%rax), %r10	# &A[i][j][0]
	leaq	(%r13,%rax), %r11	# &B[i][j][0]

	# precompute byte offsets
	mov	%r14, %rcx
	shl	$3, %rcx		# offset for i+1 (n^2 * 8)
	mov	%rbp, %rdx
	shl	$3, %rdx		# offset for j+1 (n * 8)

	# k loop from 1 to n-2
	mov	$1, %rsi		# k
.Lkloop1:
	cmp	%rbp, %rsi
	jge	.Lkend1

	mov	%rsi, %rax
	shl	$3, %rax		# k*8

	# A[i][j][k]
	mov	(%r10,%rax), %xmm0

	# A[i+1][j][k]
	mov	(%r10,%rcx,%rax), %xmm1
	# A[i-1][j][k]
	mov	%rax, %rdi
	sub	%rcx, %rdi
	mov	(%r10,%rdi), %xmm2

	# A[i][j+1][k]
	mov	(%r10,%rdx,%rax), %xmm3
	# A[i][j-1][k]
	mov	%rax, %rdi
	sub	%rdx, %rdi
	mov	(%r10,%rdi), %xmm4

	# A[i][j][k+1] and A[i][j][k-1]
	mov	8(%r10,%rax), %xmm5
	mov	-8(%r10,%rax), %xmm6

	# Compute: B = A + 0.125*(neighbors_sum - 6*A)
	vaddsd	%xmm1, %xmm0, %xmm7
	vaddsd	%xmm2, %xmm7, %xmm7
	vaddsd	%xmm3, %xmm7, %xmm7
	vaddsd	%xmm4, %xmm7, %xmm7
	vaddsd	%xmm5, %xmm7, %xmm7
	vaddsd	%xmm6, %xmm7, %xmm7	# sum of six neighbors

	vmulsd	%xmm0, %xmm0, %xmm0	# A (but this squares; fix below)

	# Actually we want 6*A, so reload original A
	mov	(%r10,%rax), %xmm0
	vmulsd	%xmm0, %xmm0, %xmm1	# A*A (temporary)
	# but we need 6*A, so:
	vmovsd	%xmm0, %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1	# A*A (not needed)

	# Better: compute 6*A directly
	vmovsd	%xmm0, %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1	# 2A
	vaddsd	%xmm0, %xmm1, %xmm1	# 3A
	vmovsd	%xmm1, %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2	# 6A

	vsubsd	%xmm2, %xmm7, %xmm7	# sum - 6A

	# multiply by 0.125
	mov	$0x3FC0000000000000, %rax	# 0.125 double
	movq	%rax, %xmm8
	vmulsd	%xmm8, %xmm7, %xmm7
	vaddsd	%xmm0, %xmm7, %xmm7	# + A

	mov	%rsi, %rax
	shl	$3, %rax		# k*8
	vmovsd	%xmm7, (%r11,%rax)

	inc	%rsi
	cmp	%rbp, %rsi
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

	# base = (i*n + j)*n  in elements, then bytes
	mov	%r8, %rax
	imul	%r14, %rax
	mov	%r9, %rcx
	imul	%rbp, %rcx
	add	%rcx, %rax
	shl	$3, %rax
	leaq	(%r13,%rax), %r10	# &B[i][j][0]
	leaq	(%r12,%rax), %r11	# &A[i][j][0]

	# offsets
	mov	%r14, %rcx
	shl	$3, %rcx		# n^2 * 8
	mov	%rbp, %rdx
	shl	$3, %rdx		# n * 8

	mov	$1, %rsi
.Lkloop2:
	cmp	%rbp, %rsi
	jge	.Lkend2

	mov	%rsi, %rax
	shl	$3, %rax		# k*8

	# B[i][j][k]
	mov	(%r10,%rax), %xmm0

	# B[i+1][j][k]
	mov	(%r10,%rcx,%rax), %xmm1
	# B[i-1][j][k]
	mov	%rax, %rdi
	sub	%rcx, %rdi
	mov	(%r10,%rdi), %xmm2

	# B[i][j+1][k]
	mov	(%r10,%rdx,%rax), %xmm3
	# B[i][j-1][k]
	mov	%rax, %rdi
	sub	%rdx, %rdi
	mov	(%r10,%rdi), %xmm4

	# B[i][j][k+1] and B[i][j][k-1]
	mov	8(%r10,%rax), %xmm5
	mov	-8(%r10,%rax), %xmm6

	vaddsd	%xmm1, %xmm0, %xmm7
	vaddsd	%xmm2, %xmm7, %xmm7
	vaddsd	%xmm3, %xmm7, %xmm7
	vaddsd	%xmm4, %xmm7, %xmm7
	vaddsd	%xmm5, %xmm7, %xmm7
	vaddsd	%xmm6, %xmm7, %xmm7

	# 6*B
	vmovsd	%xmm0, %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2

	vsubsd	%xmm2, %xmm7, %xmm7

	mov	$0x3FC0000000000000, %rax
	movq	%rax, %xmm8
	vmulsd	%xmm8, %xmm7, %xmm7
	vaddsd	%xmm0, %xmm7, %xmm7

	mov	%rsi, %rax
	shl	$3, %rax
	vmovsd	%xmm7, (%r11,%rax)

	inc	%rsi
	cmp	%rbp, %rsi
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
