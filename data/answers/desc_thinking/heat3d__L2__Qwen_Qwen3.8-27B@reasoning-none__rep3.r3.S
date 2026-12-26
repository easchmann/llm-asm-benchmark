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

	# Check if we need to do anything
	test	%r12, %r12
	jle	.Ldone

	# Step counter
	mov	%r12, %r10		# r10 = remaining steps

.Lsteps:
	test	%r10, %r10
	jle	.Ldone

	# Loop i from 1 to n-2
	mov	$1, %r8
.Li_loop:
	cmp	%r13, %r8
	jae	.Li_done

	# base_i = i * n^2 * 8
	mov	%r8, %rax
	imul	%r11, %rax		# rax = i * n^2
	shl	$3, %rax		# rax = i * n^2 * 8

	# Loop j from 1 to n-2
	mov	$1, %r9
.Lj_loop:
	cmp	%r13, %r9
	jae	.Lj_done

	# base_ij = base_i + j * n * 8
	mov	%r9, %rcx
	imul	%r13, %rcx		# rcx = j * n
	shl	$3, %rcx		# rcx = j * n * 8
	add	%rax, %rcx		# rcx = (i*n^2 + j*n) * 8

	# Loop k from 1 to n-2
	mov	$1, %r10
.Lk_loop:
	cmp	%r13, %r10
	jae	.Lk_done

	# offset = (i*n^2 + j*n + k) * 8
	mov	%r10, %rax
	shl	$3, %rax		# rax = k * 8
	add	%rcx, %rax		# rax = full offset in bytes

	# Load from src (r14)
	mov	%r14, %rbx

	# Center
	movsd	(%rbx, %rax, 1), %xmm0

	# i-1: rax - n^2*8
	mov	%r11, %r10
	shl	$3, %r10		# r10 = n^2 * 8
	mov	%rax, %r11
	sub	%r10, %r11
	movsd	(%rbx, %r11, 1), %xmm1

	# i+1: rax + n^2*8
	mov	%rax, %r11
	add	%r10, %r11
	movsd	(%rbx, %r11, 1), %xmm2

	# j-1: rax - n*8
	mov	%r13, %r10
	shl	$3, %r10		# r10 = n * 8
	mov	%rax, %r11
	sub	%r10, %r11
	movsd	(%rbx, %r11, 1), %xmm3

	# j+1: rax + n*8
	mov	%rax, %r11
	add	%r10, %r11
	movsd	(%rbx, %r11, 1), %xmm4

	# k-1: rax - 8
	mov	%rax, %r11
	sub	$8, %r11
	movsd	(%rbx, %r11, 1), %xmm5

	# k+1: rax + 8
	mov	%rax, %r11
	add	$8, %r11
	movsd	(%rbx, %r11, 1), %xmm6

	# D_i = xmm2 + xmm1 - 2*xmm0
	addsd	%xmm1, %xmm2
	movsd	%xmm0, %xmm7
	addsd	%xmm0, %xmm7
	subsd	%xmm7, %xmm2

	# D_j = xmm4 + xmm3 - 2*xmm0
	addsd	%xmm3, %xmm4
	movsd	%xmm0, %xmm7
	addsd	%xmm0, %xmm7
	subsd	%xmm7, %xmm4

	# D_k = xmm6 + xmm5 - 2*xmm0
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
	mov	%r15, %rbx
	movsd	%xmm7, (%rbx, %rax, 1)

	# Next k
	inc	%r10
	jmp	.Lk_loop

.Lk_done:
	inc	%r9
	jmp	.Lj_loop

.Lj_done:
	inc	%r8
	jmp	.Li_loop

.Li_done:
	# Swap src and dst
	xchg	%r14, %r15

	# Decrement step counter
	dec	%r10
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
