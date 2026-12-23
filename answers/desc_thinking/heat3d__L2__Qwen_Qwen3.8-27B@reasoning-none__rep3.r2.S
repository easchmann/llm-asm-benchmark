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

	# Save arguments
	mov	%rdi, %r12		# r12 = tsteps
	mov	%rsi, %r13		# r13 = n
	mov	%rdx, %r14		# r14 = A
	mov	%rcx, %r15		# r15 = B

	# Precompute constants
	# r11 = n*n (elements per i-slice)
	mov	%r13, %r11
	imul	%r13, %r11		# r11 = n^2

	# We'll use:
	# r11 = n^2
	# For offsets: i * n^2 * 8 bytes, j * n * 8 bytes, k * 8 bytes

	# Check if we need to do anything
	test	%r12, %r12
	jle	.Ldone

	# If tsteps is even, we'll end up with A as the "read" buffer at the end
	# If tsteps is odd, B will be the read buffer at the end
	# We need to track which buffer is "current A" (source) and which is "current B" (destination)

	# Let's set up a flag: if tsteps is even, src=A(r14), dst=B(r15) initially
	# After each step, swap src and dst

	# Use r10 as a counter for remaining steps
	mov	%r12, %r10

.Lsteps:
	test	%r10, %r10
	jle	.Ldone

	# One full pass: compute from src into dst for all interior points
	# src is in r14, dst is in r15

	# Loop i from 1 to n-2
	mov	$1, %r8
.Li_loop:
	cmp	%r13, %r8
	jge	.Li_done		# if i >= n, done (we go 1 to n-2 inclusive)

	# base_i = i * n^2 * 8 bytes
	mov	%r8, %rax
	imul	%r11, %rax		# rax = i * n^2
	imul	$8, %rax		# rax = i * n^2 * 8

	# Loop j from 1 to n-2
	mov	$1, %r9
.Lj_loop:
	cmp	%r13, %r9
	jge	.Lj_done

	# base_ij = base_i + j * n * 8 bytes
	mov	%r9, %rcx
	imul	%r13, %rcx		# rcx = j * n
	imul	$8, %rcx		# rcx = j * n * 8
	add	%rax, %rcx		# rcx = (i*n^2 + j*n) * 8

	# Loop k from 1 to n-2
	mov	$1, %r10
.Lk_loop:
	cmp	%r13, %r10
	jge	.Lk_done

	# offset_k = rcx + k * 8
	mov	%r10, %rax
	imul	$8, %rax		# rax = k * 8
	add	%rcx, %rax		# rax = (i*n^2 + j*n + k) * 8

	# Now load 7 values from src (r14)
	# Center: src[rax]
	mov	%r14, %rbx
	movsd	(%rbx, %rax, 1), %xmm0

	# i-1: rax - n^2*8
	mov	%r11, %r11b		# r11b = n^2
	imul	$8, %r11b		# r11b = n^2 * 8
	sub	%r11b, %rax		# but wait, we need to save rax
	# Let me restructure: use separate registers

	# Save the current offset
	mov	%rax, %r11		# r11 = current element offset
	sub	%r11b, %r11		# r11 = offset for i-1
	movsd	(%rbx, %r11, 1), %xmm1		# A[i-1,j,k]

	# i+1
	mov	%rax, %r11
	add	%r11b, %r11		# r11 = offset for i+1
	movsd	(%rbx, %r11, 1), %xmm2		# A[i+1,j,k]

	# j-1: current - n*8
	mov	%r13, %r11
	imul	$8, %r11		# r11 = n*8
	mov	%rax, %r11
	sub	%r11, %r11		# This doesn't work, let me redo

	# Let me use a cleaner approach with saved values
	mov	%rax, %r11		# r11 = center offset
	mov	%r13, %rax
	imul	$8, %rax		# rax = n*8
	sub	%rax, %r11		# r11 = center - n*8 = j-1 offset
	movsd	(%rbx, %r11, 1), %xmm3		# A[i,j-1,k]

	# j+1
	mov	%r13, %rax
	imul	$8, %rax		# rax = n*8
	add	%rax, %r11		# r11 = center + n*8 = j+1 offset
	movsd	(%rbx, %r11, 1), %xmm4		# A[i,j+1,k]

	# k-1: center - 8
	mov	%r11, %rax		# rax = j+1 offset, need center again
	# I lost center, let me fix this

	# Restart the loading with a clearer approach

	# Let me redo this section completely
.Lk_loop_fixed:
	cmp	%r13, %r10
	jge	.Lk_done

	# offset = (i*n^2 + j*n + k) * 8
	# We have rcx = (i*n^2 + j*n) * 8
	# r10 = k
	mov	%r10, %rax
	imul	$8, %rax		# rax = k * 8
	add	%rcx, %rax		# rax = full offset

	# Load center
	mov	%r14, %rbx
	movsd	(%rbx, %rax, 1), %xmm0

	# i-1: offset - n^2*8
	mov	%r11, %rax		# r11 = n^2
	imul	$8, %rax		# rax = n^2*8
	mov	%rax, %rcx
	sub	%rcx, %rax		# This is getting messy

	# Let me just compute offsets directly
	# Center offset: rax (already computed)
	# i-1 offset: rax - n^2*8
	# i+1 offset: rax + n^2*8
	# j-1 offset: rax - n*8
	# j+1 offset: rax + n*8
	# k-1 offset: rax - 8
	# k+1 offset: rax + 8

	mov	%r11, %r11_temp		# n^2
	imul	$8, %r11_temp		# n^2 * 8

	mov	%r13, %r13_temp		# n
	imul	$8, %r13_temp		# n * 8

	# i-1
	mov	%rax, %r11
	sub	%r11_temp, %r11
	movsd	(%rbx, %r11, 1), %xmm1

	# i+1
	mov	%rax, %r11
	add	%r11_temp, %r11
	movsd	(%rbx, %r11, 1), %xmm2

	# j-1
	mov	%rax, %r11
	sub	%r13_temp, %r11
	movsd	(%rbx, %r11, 1), %xmm3

	# j+1
	mov	%rax, %r11
	add	%r13_temp, %r11
	movsd	(%rbx, %r11, 1), %xmm4

	# k-1
	mov	%rax, %r11
	sub	$8, %r11
	movsd	(%rbx, %r11, 1), %xmm5

	# k+1
	mov	%rax, %r11
	add	$8, %r11
	movsd	(%rbx, %r11, 1), %xmm6

	# D_i = (i+1) - 2*center + (i-1)
	# = xmm2 + xmm1 - 2*xmm0
	addsd	%xmm1, %xmm2
	movsd	%xmm0, %xmm7
	addsd	%xmm0, %xmm7
	subsd	%xmm7, %xmm2

	# D_j = (j+1) - 2*center + (j-1)
	# = xmm4 + xmm3 - 2*xmm0
	addsd	%xmm3, %xmm4
	movsd	%xmm0, %xmm7
	addsd	%xmm0, %xmm7
	subsd	%xmm7, %xmm4

	# D_k = (k+1) - 2*center + (k-1)
	# = xmm6 + xmm5 - 2*xmm0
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

	# Store to dst
	mov	%r15, %rbx
	movsd	%xmm7, (%rbx, %rax, 1)

	# Next k
	inc	%r10
	jmp	.Lk_loop_fixed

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
	# Restore registers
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
