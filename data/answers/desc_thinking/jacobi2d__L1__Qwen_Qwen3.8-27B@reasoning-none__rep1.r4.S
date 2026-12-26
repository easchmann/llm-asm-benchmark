	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
	.p2align	4

# void jacobi2d(long tsteps, long n, double *A, double *B)
# %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B

jacobi2d:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	mov	%rsp, %rbp

	mov	%rdi, %r12		# r12 = tsteps
	mov	%rsi, %r13		# r13 = n
	mov	%rdx, %r14		# r14 = A
	mov	%rcx, %r15		# r15 = B

	# row_stride = n * 8
	mov	%r13, %rdx
	shl	$3, %rdx		# rdx = n * 8

	# i_max = n - 2
	mov	%r13, %r10
	sub	$2, %r10		# r10 = n - 2

	cmp	$1, %r12
	jl	.L_done

.L_tstep:
	dec	%r12
	jle	.L_done

	# --- Phase 1: B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j]) ---
	mov	$1, %r9		# i

.L_i1:
	cmp	%r10, %r9
	jg	.L_phase2

	mov	%r9, %rax
	imul	%r13, %rax
	shl	$3, %rax
	add	%r14, %rax		# &A[i][0]
	mov	%rax, %rbx		# rbx = rowA

	mov	%r9, %rax
	imul	%r13, %rax
	shl	$3, %rax
	add	%r15, %rax		# &B[i][0]
	mov	%rax, %r8		# r8 = rowB

	mov	$1, %r11		# j
	jmp	.L_j1_chk

.L_j1:
	mov	%r11, %rax
	shl	$3, %rax		# rax = j*8
	mov	%rax, %rcx		# rcx = j8

	# A[i][j]
	mov	%rbx, %rax
	add	%rcx, %rax
	movsd	(%rax), %xmm1

	# A[i][j-1]
	sub	$8, %rax
	addsd	(%rax), %xmm1

	# A[i][j+1]
	add	$16, %rax
	addsd	(%rax), %xmm1

	# A[i+1][j]
	mov	%rbx, %rax
	add	%rdx, %rax		# rowA + row_stride
	add	%rcx, %rax
	addsd	(%rax), %xmm1

	# A[i-1][j]
	mov	%rbx, %rax
	sub	%rdx, %rax		# rowA - row_stride
	add	%rcx, %rax
	addsd	(%rax), %xmm1

	# Multiply by 0.2
	mulsd	.LLC_0(%rip), %xmm1

	# Store to B[i][j]
	mov	%r8, %rax
	add	%rcx, %rax
	movsd	%xmm1, (%rax)

	inc	%r11

.L_j1_chk:
	cmp	%r10, %r11
	jle	.L_j1

	inc	%r9
	jmp	.L_i1

.L_phase2:
	# --- Phase 2: A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j]) ---
	mov	$1, %r9		# i

.L_i2:
	cmp	%r10, %r9
	jg	.L_tstep_chk

	mov	%r9, %rax
	imul	%r13, %rax
	shl	$3, %rax
	add	%r15, %rax		# &B[i][0]
	mov	%rax, %rbx		# rbx = rowB (source)

	mov	%r9, %rax
	imul	%r13, %rax
	shl	$3, %rax
	add	%r14, %rax		# &A[i][0]
	mov	%rax, %r8		# r8 = rowA (dest)

	mov	$1, %r11		# j
	jmp	.L_j2_chk

.L_j2:
	mov	%r11, %rax
	shl	$3, %rax		# rax = j*8
	mov	%rax, %rcx		# rcx = j8

	# B[i][j]
	mov	%rbx, %rax
	add	%rcx, %rax
	movsd	(%rax), %xmm1

	# B[i][j-1]
	sub	$8, %rax
	addsd	(%rax), %xmm1

	# B[i][j+1]
	add	$16, %rax
	addsd	(%rax), %xmm1

	# B[i+1][j]
	mov	%rbx, %rax
	add	%rdx, %rax		# rowB + row_stride
	add	%rcx, %rax
	addsd	(%rax), %xmm1

	# B[i-1][j]
	mov	%rbx, %rax
	sub	%rdx, %rax		# rowB - row_stride
	add	%rcx, %rax
	addsd	(%rax), %xmm1

	# Multiply by 0.2
	mulsd	.LLC_0(%rip), %xmm1

	# Store to A[i][j]
	mov	%r8, %rax
	add	%rcx, %rax
	movsd	%xmm1, (%rax)

	inc	%r11

.L_j2_chk:
	cmp	%r10, %r11
	jle	.L_j2

	inc	%r9
	jmp	.L_i2

.L_tstep_chk:
	cmp	$1, %r12
	jge	.L_tstep

.L_done:
	mov	%rbp, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.data
	.align 8
.LLC_0:
	.quad	0x3fc999999999999a	# 0.2

	.size	jacobi2d, .L_end - jacobi2d

.L_end:
