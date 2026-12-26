.text
.globl heat3d

# heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	push	%r11
	push	%r10
	push	%r9
	push	%r8

	# Save arguments
	mov	%rdi, %r12		# r12 = tsteps
	mov	%rsi, %r13		# r13 = n
	mov	%rdx, %r14		# r14 = A (src pointer)
	mov	%rcx, %r15		# r15 = B (dst pointer)

	# Precompute n^2
	mov	%r13, %r11
	imul	%r13, %r11		# r11 = n^2

	# Precompute byte offsets
	mov	%r11, %r10
	shl	$3, %r10		# r10 = n^2 * 8 (stride in bytes for i)
	mov	%r13, %r11
	shl	$3, %r11		# r11 = n * 8 (stride in bytes for j)

	# Check if we need to do anything
	test	%r12, %r12
	jle	.Ldone

	# Step counter
	mov	%r12, %r10
	mov	%r12, %rbx		# rbx = remaining steps

.Lsteps:
	test	%rbx, %rbx
	jle	.Ldone

	# Loop i from 1 to n-2
	mov	$1, %r8
.Li_loop:
	cmp	%r13, %r8
	jae	.Li_done

	# base_i = i * n^2 * 8
	mov	%r8, %r9
	mov	%r13, %r10
	imul	%r10, %r9		# r9 = i * n
	mov	%r13, %r10
	imul	%r10, %r9		# r9 = i * n^2
	shl	$3, %r9		# r9 = i * n^2 * 8

	# Loop j from 1 to n-2
	mov	$1, %r10
.Lj_loop:
	cmp	%r13, %r10
	jae	.Lj_done

	# base_ij = base_i + j * n * 8
	mov	%r10, %r11
	mov	%r13, %r12
	imul	%r12, %r11		# r11 = j * n
	shl	$3, %r11		# r11 = j * n * 8
	add	%r9, %r11		# r11 = (i*n^2 + j*n) * 8

	# Loop k from 1 to n-2
	mov	$1, %r12
.Lk_loop:
	cmp	%r13, %r12
	jae	.Lk_done

	# offset = (i*n^2 + j*n + k) * 8
	mov	%r12, %r8
	shl	$3, %r8		# r8 = k * 8
	add	%r11, %r8		# r8 = full offset in bytes

	# Load from src (r14)
	# Center
	movsd	(%r14, %r8, 1), %xmm0

	# i-1: r8 - n^2*8
	mov	%r8, %r9
	mov	%r13, %r10
	mov	%r13, %r12
	imul	%r12, %r10		# r10 = n^2
	shl	$3, %r10		# r10 = n^2 * 8
	sub	%r10, %r9
	movsd	(%r14, %r9, 1), %xmm1

	# i+1: r8 + n^2*8
	mov	%r8, %r9
	mov	%r13, %r10
	mov	%r13, %r12
	imul	%r12, %r10		# r10 = n^2
	shl	$3, %r10		# r10 = n^2 * 8
	add	%r10, %r9
	movsd	(%r14, %r9, 1), %xmm2

	# j-1: r8 - n*8
	mov	%r8, %r9
	mov	%r13, %r10
	shl	$3, %r10		# r10 = n * 8
	sub	%r10, %r9
	movsd	(%r14, %r9, 1), %xmm3

	# j+1: r8 + n*8
	mov	%r8, %r9
	mov	%r13, %r10
	shl	$3, %r10		# r10 = n * 8
	add	%r10, %r9
	movsd	(%r14, %r9, 1), %xmm4

	# k-1: r8 - 8
	mov	%r8, %r9
	sub	$8, %r9
	movsd	(%r14, %r9, 1), %xmm5

	# k+1: r8 + 8
	mov	%r8, %r9
	add	$8, %r9
	movsd	(%r14, %r9, 1), %xmm6

	# D_i = (i+1) + (i-1) - 2*center
	addsd	%xmm1, %xmm2
	movsd	%xmm0, %xmm7
	addsd	%xmm0, %xmm7
	subsd	%xmm7, %xmm2

	# D_j = (j+1) + (j-1) - 2*center
	addsd	%xmm3, %xmm4
	movsd	%xmm0, %xmm7
	addsd	%xmm0, %xmm7
	subsd	%xmm7, %xmm4

	# D_k = (k+1) + (k-1) - 2*center
	addsd	%xmm5, %xmm6
	movsd	%xmm0, %xmm7
	addsd	%xmm0, %xmm7
	subsd	%xmm7, %xmm6

	# Sum = D_i + D_j + D_k
	addsd	%xmm4, %xmm2
	addsd	%xmm6, %xmm2

	# result = center + 0.125 * Sum
	movsd	.Lc0125(%rip), %xmm7
	mulsd	%xmm2, %xmm7
	addsd	%xmm0, %xmm7

	# Store to dst (r15)
	movsd	%xmm7, (%r15, %r8, 1)

	# Next k
	inc	%r12
	jmp	.Lk_loop

.Lk_done:
	inc	%r10
	jmp	.Lj_loop

.Lj_done:
	inc	%r8
	jmp	.Li_loop

.Li_done:
	# Swap src and dst
	xchg	%r14, %r15

	# Decrement step counter
	dec	%rbx
	jmp	.Lsteps

.Ldone:
	pop	%r8
	pop	%r9
	pop	%r10
	pop	%r11
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

.data
.Lc0125:
	.quad	0x3FC0000000000000		# 0.125
