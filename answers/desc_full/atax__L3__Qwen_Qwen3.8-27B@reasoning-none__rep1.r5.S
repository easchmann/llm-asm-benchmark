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
	mov	r12q, rdiq		# r12 = m
	mov	r13q, rsiq		# r13 = n
	mov	r14q, rdxq		# r14 = A
	mov	r15q, rcxq		# r15 = x
	mov	rbxq, r8q		# rbx = y
	mov	r10q, r9q		# r10 = tmp

	# ============================================================
	# Step 1: tmp = A * x
	# For each row i (0..m-1):
	#   tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]
	# ============================================================

	mov	raxq, r14q		# rax = A (row pointer)
	mov	rcxq, r15q		# rcx = x (column vector pointer)
	mov	r11q, r12q		# r11 = m (row count, counting down)

.Lstep1_loop:
	cmp	r11q, $0
	jne	.Lstep1_body
	jmp	.Lstep1_end

.Lstep1_body:
	# Accumulate dot product of current A row and x
	pxor	%xmm0, %xmm0
	mov	rdxq, r13q		# rdx = n (column count)

.Lstep1_inner:
	cmp	rdxq, $0
	jne	.Lstep1_inner_body
	jmp	.Lstep1_inner_end

.Lstep1_inner_body:
	movsd	(%rax), %xmm1	# load A[i, j]
	movsd	(%rcx), %xmm2	# load x[j]
	mulpd	%xmm2, %xmm1
	addpd	%xmm1, %xmm0	# accumulate

	add	raxq, $8
	add	rcxq, $8
	dec	rdxq
	jmp	.Lstep1_inner

.Lstep1_inner_end:
	# Store to tmp[i]
	movsd	%xmm0, (%r10)
	add	r10q, $8

	# Advance A pointer by n*8 (skip to next row)
	# rax has already advanced by n*8 in the inner loop
	# Reset x pointer for next row
	mov	rcxq, r15q

	dec	r11q
	jmp	.Lstep1_loop

.Lstep1_end:
	# ============================================================
	# Step 2: y = A^T * tmp
	# y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i]
	# ============================================================
	# For each column j, we stride through A by n*8 elements (in bytes: n*8*8 = n*64).

	mov	r11q, r13q		# r11 = n (number of columns)
	
	# Reset r10 to original tmp base
	# r10 was advanced by m*8, so subtract m*8
	mov	rdxq, r12q		# m
	shl	rdxq, $3		# m*8
	sub	r10q, rdxq		# r10 = original tmp base
	mov	rcxq, r10q		# rcx = tmp base

	# Now set up for step 2
	# rax will point to A[j] for current column j
	# Initially j=0, so rax = A
	mov	raxq, r14q		# rax = A (points to A[0,0])

.Lstep2_loop:
	cmp	r11q, $0
	jne	.Lstep2_body
	jmp	.Lstep2_end

.Lstep2_body:
	# Accumulate y[j] = sum_i A[i*n + j] * tmp[i]
	pxor	%xmm0, %xmm0
	mov	rdxq, r12q		# rdx = m (row count)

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
	mov	r8q, r13q		# n
	shl	r8q, $3		# n*8
	add	raxq, r8q

	add	rcxq, $8
	dec	rdxq
	jmp	.Lstep2_inner

.Lstep2_inner_end:
	# Store to y[j]
	movsd	%xmm0, (%rbx)
	add	rbxq, $8

	# Advance A pointer by 8 (next column in same row start)
	add	raxq, $8

	dec	r11q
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
