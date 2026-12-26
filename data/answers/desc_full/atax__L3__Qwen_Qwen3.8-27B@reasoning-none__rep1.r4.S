	.text
	.globl atax
	.type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# System V x86-64 calling convention:
# rdi = m
# rsi = n
# rdx = A (const double *)
# rcx = x (const double *)
# r8  = y (double *)
# r9  = tmp (double *)

atax:
	push	rbp
	mov	rbp, rsp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15
	push	r11
	push	r10
	push	rax
	push	rcx
	push	rdx
	push	r8

	# Save arguments into callee-saved registers
	mov	r12, rdi		# r12 = m
	mov	r13, rsi		# r13 = n
	mov	r14, rdx		# r14 = A
	mov	r15, rcx		# r15 = x
	mov	rbx, r8		# rbx = y
	mov	r10, r9		# r10 = tmp

	# ============================================================
	# Step 1: tmp = A * x
	# For each row i (0..m-1):
	#   tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]
	# ============================================================

	mov	rax, r14		# rax = A (row pointer)
	mov	rcx, r15		# rcx = x (column vector pointer)
	mov	r11, r12		# r11 = m (row count, counting down)

.Lstep1_loop:
	cmp	r11q, $0
	jne	.Lstep1_body
	jmp	.Lstep1_end

.Lstep1_body:
	# Accumulate dot product of current A row and x
	pxor	%xmm0, %xmm0
	mov	rdx, r13		# rdx = n (column count)

.Lstep1_inner:
	cmp	rdxq, $0
	jne	.Lstep1_inner_body
	jmp	.Lstep1_inner_end

.Lstep1_inner_body:
	movsd	(%rax), %xmm1	# load A[i, j]
	movsd	(%rcx), %xmm2	# load x[j]
	mulpd	%xmm2, %xmm1
	addpd	%xmm1, %xmm0	# accumulate

	add	rax, $8
	add	rcx, $8
	dec	rdx
	jmp	.Lstep1_inner

.Lstep1_inner_end:
	# Store to tmp[i]
	movsd	%xmm0, (%r10)
	add	r10, $8

	# Advance A pointer by n*8 (skip to next row)
	# rax has already advanced by n*8 in the inner loop
	# Reset x pointer for next row
	mov	rcx, r15

	dec	r11
	jmp	.Lstep1_loop

.Lstep1_end:
	# ============================================================
	# Step 2: y = A^T * tmp
	# y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i]
	# ============================================================
	# For each column j, we stride through A by n*8 elements (in bytes: n*8*8 = n*64).
	# Let me use:
	# rax = pointer to A[j] (start of column j)
	# rcx = pointer to tmp[0]
	# r11 = n (column count, counting down)

	mov	r11, r13		# r11 = n (number of columns)
	mov	rcx, r10		# rcx = tmp base (r10 was advanced by m*8, so subtract m*8)
	mov	rdx, r12		# m
	shl	rdx, $3		# m*8
	sub	r10, rdx		# r10 = original tmp base
	mov	rcx, r10		# rcx = tmp base

	# Now set up for step 2
	# rax will point to A[j] for current column j
	# Initially j=0, so rax = A
	mov	rax, r14		# rax = A (points to A[0,0])

.Lstep2_loop:
	cmp	r11q, $0
	jne	.Lstep2_body
	jmp	.Lstep2_end

.Lstep2_body:
	# Accumulate y[j] = sum_i A[i*n + j] * tmp[i]
	pxor	%xmm0, %xmm0
	mov	rdx, r12		# rdx = m (row count)

.Lstep2_inner:
	cmp	rdxq, $0
	jne	.Lstep2_inner_body
	jmp	.Lstep2_inner_end

.Lstep2_inner_body:
	movsd	(%rax), %xmm1	# load A[i, j]
	movsd	(%rcx), %xmm2	# load tmp[i]
	mulpd	%xmm2, %xmm1
	addpd	%xmm1, %xmm0

	# Advance A pointer by n*8 (stride to next row in same column)
	# n*8 bytes = n*8
	mov	r8, r13		# n
	shl	r8, $3		# n*8
	add	rax, r8

	add	rcx, $8
	dec	rdx
	jmp	.Lstep2_inner

.Lstep2_inner_end:
	# Store to y[j]
	movsd	%xmm0, (%rbx)
	add	rbx, $8

	# Advance A pointer by 8 (next column in same row start)
	add	rax, $8

	dec	r11
	jmp	.Lstep2_loop

.Lstep2_end:
	# Done
	pop	r8
	pop	rdx
	pop	rcx
	pop	rax
	pop	r10
	pop	r11
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	ret

	.size atax, .-atax
