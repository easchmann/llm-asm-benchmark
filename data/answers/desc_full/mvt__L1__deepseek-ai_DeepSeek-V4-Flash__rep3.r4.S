	.text
	.globl	mvt
	.type	mvt, @function

# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
#   rdi = n
#   rsi = x1
#   rdx = x2
#   rcx = y_1
#   r8  = y_2
#   r9  = A

mvt:
	# Save callee-saved registers
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r10		# r10 = n

	# ---------------- Row-oriented loop for x1 ----------------
	xor	%r12, %r12		# i = 0
.L_row_loop:
	cmp	%r10, %r12
	jge	.L_row_done

	# r13 = &A[i*n]
	mov	%r12, %rax
	imul	%r10, %rax
	lea	(%r9,%rax,8), %r13

	# Zero 4 vector accumulators
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	xor	%r14, %r14		# j = 0
.L_row_inner:
	cmp	%r10, %r14
	jge	.L_row_accumulate

	# How many elements left?
	mov	%r10, %rax
	sub	%r14, %rax
	cmp	$8, %rax
	jl	.L_row_vector_4

	# Vector step: process 8 elements (two YMM loads)
	vmovupd	(%rcx,%r14,8), %ymm4
	vmovupd	(%r13,%r14,8), %ymm5
	vfmadd231pd %ymm4, %ymm5, %ymm0

	vmovupd	32(%rcx,%r14,8), %ymm4
	vmovupd	32(%r13,%r14,8), %ymm5
	vfmadd231pd %ymm4, %ymm5, %ymm1

	add	$8, %r14
	jmp	.L_row_inner

.L_row_vector_4:
	# Check for at least 4 elements remaining
	mov	%r10, %rax
	sub	%r14, %rax
	cmp	$4, %rax
	jl	.L_row_scalar

	# Vector step: process 4 elements
	vmovupd	(%rcx,%r14,8), %ymm4
	vmovupd	(%r13,%r14,8), %ymm5
	vfmadd231pd %ymm4, %ymm5, %ymm2

	add	$4, %r14
	jmp	.L_row_inner

.L_row_scalar:
	# Scalar tail (0-3 elements)
.L_row_scalar_loop:
	cmp	%r10, %r14
	jge	.L_row_accumulate
	movsd	(%rcx,%r14,8), %xmm4
	mulsd	(%r13,%r14,8), %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	inc	%r14
	jmp	.L_row_scalar_loop

.L_row_accumulate:
	# Horizontal sum of ymm0+ymm1+ymm2+ymm3 (plus scalar in ymm3 low)
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# Add to x1[i]
	addsd	(%rsi,%r12,8), %xmm0
	movsd	%xmm0, (%rsi,%r12,8)

	inc	%r12
	jmp	.L_row_loop

.L_row_done:

	# ---------------- Column-oriented loop for x2 ----------------
	# Process 4 columns at a time
	xor	%r12, %r12		# i = 0
.L_col_outer:
	cmp	%r10, %r12
	jge	.L_col_done

	# How many columns left?
	mov	%r10, %rax
	sub	%r12, %rax
	cmp	$4, %rax
	jl	.L_col_scalar_outer

	# Process columns i, i+1, i+2, i+3
	# ymm0 holds partial sums for these 4 columns
	vxorpd	%ymm0, %ymm0, %ymm0

	xor	%r14, %r14		# j = 0
.L_col_vec_inner:
	cmp	%r10, %r14
	jge	.L_col_vec_accumulate

	# Load y_2[j] and broadcast
	movsd	(%r8,%r14,8), %xmm4
	vbroadcastsd	%xmm4, %ymm4

	# Load A[j*n + i] .. A[j*n + i+3]
	mov	%r14, %rax
	imul	%r10, %rax
	lea	(%r9,%rax,8), %r15
	lea	(%r15,%r12,8), %r15
	vmovupd	(%r15), %ymm5

	# FMA: ymm0 += ymm4 * ymm5
	vfmadd231pd	%ymm4, %ymm5, %ymm0

	inc	%r14
	jmp	.L_col_vec_inner

.L_col_vec_accumulate:
	# Add to x2[i], x2[i+1], x2[i+2], x2[i+3]
	vaddpd	(%rdx,%r12,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx,%r12,8)

	add	$4, %r12
	jmp	.L_col_outer

.L_col_scalar_outer:
	# Handle remaining columns one at a time
.L_col_scalar_col:
	cmp	%r10, %r12
	jge	.L_col_done

	vxorpd	%xmm0, %xmm0, %xmm0
	xor	%r14, %r14		# j = 0
.L_col_scalar_inner:
	cmp	%r10, %r14
	jge	.L_col_scalar_accumulate

	mov	%r14, %rax
	imul	%r10, %rax
	add	%r12, %rax
	movsd	(%r8,%r14,8), %xmm4
	mulsd	(%r9,%rax,8), %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	inc	%r14
	jmp	.L_col_scalar_inner

.L_col_scalar_accumulate:
	addsd	(%rdx,%r12,8), %xmm0
	movsd	%xmm0, (%rdx,%r12,8)

	inc	%r12
	jmp	.L_col_scalar_col

.L_col_done:
	# Restore and return
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

	.size	mvt, .-mvt
