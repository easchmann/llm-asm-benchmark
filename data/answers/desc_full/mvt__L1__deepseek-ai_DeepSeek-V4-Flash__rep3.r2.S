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
#
# We use r10, r11, r12, r13, r14, r15 as needed.
# We use AVX2 for 4‑double vectors.

mvt:
	# Save callee-saved registers
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# n = rdi
	test	%rdi, %rdi
	jz	.done

	mov	%rdi, %r10		# r10 = n (loop bound)

	# ---------------- Row-oriented loop for x1 ----------------
	xor	%r12, %r12		# i = 0
.L_row_loop:
	cmp	%r10, %r12
	jge	.L_row_done

	# pointer to A[i*n] in r13
	mov	%r12, %rax
	imul	%r10, %rax
	lea	(%r9,%rax,8), %r13

	# zero the 4 accumulators
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	# j = 0
	xor	%r14, %r14
.L_row_inner:
	cmp	%r10, %r14
	jge	.L_row_accumulate

	# how many elements left?
	mov	%r10, %rax
	sub	%r14, %rax
	cmp	$4, %rax
	jl	.L_row_scalar

	# vector step: process 4 doubles (AVX2)
	vmovupd	(%rcx,%r14,8), %ymm4
	vmovupd	(%r13,%r14,8), %ymm5
	vfmadd231pd %ymm4, %ymm5, %ymm0

	vmovupd	16(%rcx,%r14,8), %ymm4
	vmovupd	16(%r13,%r14,8), %ymm5
	vfmadd231pd %ymm4, %ymm5, %ymm1

	vmovupd	32(%rcx,%r14,8), %ymm4
	vmovupd	32(%r13,%r14,8), %ymm5
	vfmadd231pd %ymm4, %ymm5, %ymm2

	vmovupd	48(%rcx,%r14,8), %ymm4
	vmovupd	48(%r13,%r14,8), %ymm5
	vfmadd231pd %ymm4, %ymm5, %ymm3

	add	$4, %r14
	jmp	.L_row_inner

.L_row_scalar:
	# scalar tail (at most 3 elements)
.L_row_scalar_loop:
	cmp	%r10, %r14
	jge	.L_row_accumulate
	movsd	(%rcx,%r14,8), %xmm4
	mulsd	(%r13,%r14,8), %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	inc	%r14
	jmp	.L_row_scalar_loop

.L_row_accumulate:
	# Horizontal sum of ymm0..ymm3
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# add to x1[i]
	addsd	(%rsi,%r12,8), %xmm0
	movsd	%xmm0, (%rsi,%r12,8)

	inc	%r12
	jmp	.L_row_loop

.L_row_done:

	# ---------------- Column-oriented loop for x2 ----------------
	xor	%r12, %r12		# i = 0
.L_col_loop:
	cmp	%r10, %r12
	jge	.L_col_done

	# zero accumulators
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	# j = 0
	xor	%r14, %r14
.L_col_inner:
	cmp	%r10, %r14
	jge	.L_col_accumulate

	mov	%r10, %rax
	sub	%r14, %rax
	cmp	$4, %rax
	jl	.L_col_scalar

	# load 4 y_2 values starting at j
	vmovupd	(%r8,%r14,8), %ymm4

	# address of A[j*n + i] for j = r14
	mov	%r14, %rax
	imul	%r10, %rax
	add	%r12, %rax
	lea	(%r9,%rax,8), %r15
	vmovupd	(%r15), %ymm5
	vfmadd231pd %ymm4, %ymm5, %ymm0

	# second element: j+1
	mov	%r14, %rax
	add	$1, %rax
	imul	%r10, %rax
	add	%r12, %rax
	lea	(%r9,%rax,8), %r15
	vmovupd	16(%r8,%r14,8), %ymm4  # y_2[j+1]
	vmovupd	(%r15), %ymm5
	vfmadd231pd %ymm4, %ymm5, %ymm1

	# third element: j+2
	mov	%r14, %rax
	add	$2, %rax
	imul	%r10, %rax
	add	%r12, %rax
	lea	(%r9,%rax,8), %r15
	vmovupd	32(%r8,%r14,8), %ymm4  # y_2[j+2]
	vmovupd	(%r15), %ymm5
	vfmadd231pd %ymm4, %ymm5, %ymm2

	# fourth element: j+3
	mov	%r14, %rax
	add	$3, %rax
	imul	%r10, %rax
	add	%r12, %rax
	lea	(%r9,%rax,8), %r15
	vmovupd	48(%r8,%r14,8), %ymm4  # y_2[j+3]
	vmovupd	(%r15), %ymm5
	vfmadd231pd %ymm4, %ymm5, %ymm3

	add	$4, %r14
	jmp	.L_col_inner

.L_col_scalar:
.L_col_scalar_loop:
	cmp	%r10, %r14
	jge	.L_col_accumulate
	mov	%r14, %rax
	imul	%r10, %rax
	add	%r12, %rax
	movsd	(%r8,%r14,8), %xmm4
	mulsd	(%r9,%rax,8), %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	inc	%r14
	jmp	.L_col_scalar_loop

.L_col_accumulate:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addsd	(%rdx,%r12,8), %xmm0
	movsd	%xmm0, (%rdx,%r12,8)

	inc	%r12
	jmp	.L_col_loop

.L_col_done:

	# restore registers and return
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
