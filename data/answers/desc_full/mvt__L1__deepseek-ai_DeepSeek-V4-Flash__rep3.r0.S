	.text
	.globl	mvt
	.type	mvt, @function

# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
# Registers:
#   rdi = n
#   rsi = x1
#   rdx = x2
#   rcx = y_1
#   r8  = y_2
#   r9  = A
# We'll use other registers as need for indexing and accumulation.

mvt:
	# Save callee-saved registers we will use
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# n in rdi. If n == 0 (shouldn't happen, but safe), just return.
	test	%rdi, %rdi
	jz	.done

	mov	%rdi, %r10		# r10 = n (number of rows/columns)
	mov	%rdi, %r11		# r11 = n (used for column loop)

	# ---- Row-major loop for x1 ----
	# For i = 0 .. n-1:
	#   x1[i] += sum_j A[i*n + j] * y_1[j]
	# We can unroll by 4 to use AVX2.

	xor	%r12, %r12		# i = 0
row_loop:
	cmp	%r10, %r12
	jge	.row_done

	# compute pointer to row i: A + i*n
	mov	%r12, %rax
	imul	%r10, %rax		# rax = i*n
	lea	(%r9,%rax,8), %r13	# r13 = &A[i*n]

	# vector accumulators: ymm0..ymm3 for 4 partial sums
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	# j = 0
	xor	%r14, %r14
row_inner:
	cmp	%r10, %r14
	jge	.row_accumulate

	# compute if we can do 4 at a time (AVX2)
	mov	%r10, %rax
	sub	%r14, %rax		# remaining = n - j
	cmp	$4, %rax
	jl	.row_scalar

	# load 4 y_1 values
	vmovupd	(%rcx,%r14,8), %ymm4
	# load 4 A values
	vmovupd	(%r13,%r14,8), %ymm5
	vfmadd231pd %ymm4, %ymm5, %ymm0	# ymm0 += A[j] * y_1[j]

	vmovupd	16(%rcx,%r14,8), %ymm4
	vmovupd	16(%r13,%r14,8), %ymm5
	vfmadd231pd %ymm4, %ymm5, %ymm1

	vmovupd	32(%rcx,%r14,8), %ymm4
	vmovupd	32(%r13,%r14,8), %ymm5
	vfmadd231pd %ymm4, %ymm5, %ymm2

	vmovupd	48(%rcx,%r14,8), %ymm4
	vmovupd	48(%r13,%r14,8), %ymm5
	vfmadd231pd %ymm4, %ymm5, %ymm3

	add	$8, %r14		# j += 4 (each is element)
	jmp	row_inner

.row_scalar:
	# scalar tail
	mov	%r14, %rax
	sub	%r10, %rax
	neg	%rax			# remaining = n - j
	# handle one at a time
scalar_row:
	cmp	%r10, %r14
	jge	.row_accumulate
	movsd	(%rcx,%r14,8), %xmm4
	mulsd	(%r13,%r14,8), %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0	# accumulate into xmm0 (first scalar lane)
	inc	%r14
	jmp	scalar_row

.row_accumulate:
	# horizontal sum of ymm0..ymm3 (4 doubles each)
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	# ymm0 now has sum of 4 groups

	# reduce within ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# add to x1[i]
	addsd	(%rsi,%r12,8), %xmm0
	movsd	%xmm0, (%rsi,%r12,8)

	inc	%r12
	jmp	row_loop

.row_done:

	# ---- Column-major loop for x2 ----
	# For i = 0 .. n-1:
	#   x2[i] += sum_j A[j*n + i] * y_2[j]
	# We again use vectorization.

	xor	%r12, %r12		# i = 0
col_loop:
	cmp	%r11, %r12
	jge	.col_done

	# vector accumulators
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	# j = 0
	xor	%r14, %r14
col_inner:
	cmp	%r11, %r14
	jge	.col_accumulate

	# remaining
	mov	%r11, %rax
	sub	%r14, %rax
	cmp	$4, %rax
	jl	.col_scalar

	# load 4 y_2 values
	vmovupd	(%r8,%r14,8), %ymm4

	# compute address of A[j*n + i]
	mov	%r14, %rax
	imul	%r11, %rax		# j*n
	add	%r12, %rax		# + i
	lea	(%r9,%rax,8), %r15

	vmovupd	(%r15), %ymm5
	vfmadd231pd %ymm4, %ymm5, %ymm0

	# next 3
	add	$2, %r14
	mov	%r14, %rax
	imul	%r11, %rax
	add	%r12, %rax
	lea	(%r9,%rax,8), %r15

	vmovupd	(%rcx,%r14,8), %ymm4	# reuse y_2 still in r8? Actually we use r8
	# careful: r8 is y_2, rcx is y_1 — better keep correct
	# Actually for loading y_2 we should use r8
	vmovupd	(%r8,%r14,8), %ymm4
	vmovupd	(%r15), %ymm5
	vfmadd231pd %ymm4, %ymm5, %ymm1

	add	$2, %r14		# total +4
	mov	%r14, %rax
	imul	%r11, %rax
	add	%r12, %rax
	lea	(%r9,%rax,8), %r15

	vmovupd	(%r8,%r14,8), %ymm4
	vmovupd	(%r15), %ymm5
	vfmadd231pd %ymm4, %ymm5, %ymm2

	add	$2, %r14
	mov	%r14, %rax
	imul	%r11, %rax
	add	%r12, %rax
	lea	(%r9,%rax,8), %r15

	vmovupd	(%r8,%r14,8), %ymm4
	vmovupd	(%r15), %ymm5
	vfmadd231pd %ymm4, %ymm5, %ymm3

	add	$2, %r14		# r14 now points to next group
	jmp	col_inner

.col_scalar:
	cmp	%r11, %r14
	jge	.col_accumulate

	mov	%r14, %rax
	imul	%r11, %rax
	add	%r12, %rax
	movsd	(%r8,%r14,8), %xmm4
	mulsd	(%r9,%rax,8), %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	inc	%r14
	jmp	col_scalar

.col_accumulate:
	# horizontal sum of ymm0..ymm3
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# add to x2[i]
	addsd	(%rdx,%r12,8), %xmm0
	movsd	%xmm0, (%rdx,%r12,8)

	inc	%r12
	jmp	col_loop

.col_done:

	# restore registers
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

.done:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

	.size	mvt, .-mvt
