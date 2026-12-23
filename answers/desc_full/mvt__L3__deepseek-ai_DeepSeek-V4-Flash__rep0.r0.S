	.text
	.globl mvt
	.type mvt, @function

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

mvt:
	push	%rbp
	mov	%rsp, %rbp

	# Save callee-saved registers we will use
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# For simplicity, move arguments to registers we keep
	mov	%rdi, %r10		# n in r10
	mov	%rsi, %r11		# x1 in r11
	mov	%rdx, %r12		# x2 in r12
	mov	%rcx, %r13		# y_1 in r13
	mov	%r8, %r14		# y_2 in r14
	mov	%r9, %r15		# A in r15

	# Check for n == 0 (shouldn't happen per spec, but safe)
	test	%r10, %r10
	jle	.done

	# We'll use:
	# r8  = row index i
	# r9  = column index j / temporary
	# rbx = pointer for A row start
	# rcx = temporary for inner loop

	xor	%r8d, %r8d		# i = 0

.outer_loop:
	# ---- Compute x1[i] += sum_j A[i*n + j] * y_1[j] ----
	# We will accumulate in a double register, e.g., xmm0
	vxorpd	%xmm0, %xmm0, %xmm0	# sum = 0.0

	# Pointer to row start of A: A + i*n
	mov	%r15, %rbx
	mov	%r8, %rax
	imul	%r10, %rax		# rax = i * n
	shl	$3, %rax		# 8 bytes per double
	add	%rax, %rbx		# rbx = &A[i*n]

	xor	%r9d, %r9d		# j = 0

.inner_mul1:
	# sum += A[i*n + j] * y_1[j]
	vmovsd	(%rbx,%r9,8), %xmm1	# load A element
	vmovsd	(%r13,%r9,8), %xmm2	# load y_1 element
	vmulsd	%xmm2, %xmm1, %xmm1	# multiply
	vaddsd	%xmm1, %xmm0, %xmm0	# add to sum

	inc	%r9
	cmp	%r10, %r9
	jl	.inner_mul1

	# x1[i] += sum
	vaddsd	(%r11,%r8,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%r8,8)

	# ---- Compute x2[i] += sum_j A[j*n + i] * y_2[j] ----
	# This is essentially the ith column of A multiplied by y_2.
	vxorpd	%xmm0, %xmm0, %xmm0	# sum = 0.0

	xor	%r9d, %r9d		# j = 0

.inner_mul2:
	# A[j*n + i] = *(A + j*n + i)
	mov	%r15, %rax
	mov	%r9, %rcx
	imul	%r10, %rcx		# rcx = j * n
	add	%r8, %rcx		# rcx = j*n + i
	vmovsd	(%r15,%rcx,8), %xmm1	# load A[j*n + i]
	vmovsd	(%r14,%r9,8), %xmm2	# load y_2[j]
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	inc	%r9
	cmp	%r10, %r9
	jl	.inner_mul2

	# x2[i] += sum
	vaddsd	(%r12,%r8,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r12,%r8,8)

	# next i
	inc	%r8
	cmp	%r10, %r8
	jl	.outer_loop

.done:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	mvt, .-mvt
