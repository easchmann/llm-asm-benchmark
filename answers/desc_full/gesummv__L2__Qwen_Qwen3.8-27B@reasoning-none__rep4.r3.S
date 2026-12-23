	.file	"gesummv.S"
	.text
	.globl	gesummv
	.type	gesummv, @function

gesummv:
	push	rbp
	mov	rbp, rsp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15
	push	r11
	push	r10

	# System V calling convention for x86-64:
	# rdi = n
	# rsi = alpha (not used in registers per ABI for doubles? Actually doubles go in xmm0, xmm1, ...)
	# Wait, the function signature is:
	# void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
	#
	# According to System V ABI:
	# Integer/pointer args go in: rdi, rsi, rdx, rcx, r8, r9, ...
	# Floating point args go in: xmm0, xmm1, xmm2, ...
	#
	# But here we have a mix. Let's count:
	# 1. long n -> rdi
	# 2. double alpha -> xmm0
	# 3. double beta -> xmm1
	# 4. const double *A -> rsi
	# 5. const double *B -> rdx
	# 6. double *tmp -> rcx
	# 7. const double *x -> r8
	# 8. double *y -> r9
	#
	# So:
	# rdi = n
	# xmm0 = alpha
	# xmm1 = beta
	# rsi = A
	# rdx = B
	# rcx = tmp
	# r8 = x
	# r9 = y

	mov	rbx, rdi		# rbx = n
	mov	r12, rsi		# r12 = A
	mov	r13, rdx		# r13 = B
	mov	r14, rcx		# r14 = tmp
	mov	r15, r8		# r15 = x
	mov	r10, r9		# r10 = y

	# Save alpha and beta
	movsd	xmm2, xmm0	# xmm2 = alpha
	movsd	xmm3, xmm1	# xmm3 = beta

	# Loop 1: Compute tmp = A * x
	# For each i from 0 to n-1:
	#   tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]

	mov	rax, 0		# i = 0
	.loop1:
	cmp	rax, rbx
	jge	.loop1_done

	# Compute row i of A dotted with x
	pxor	xmm0, xmm0		# accumulator = 0

	# A row i base = A + i*n*8
	mov	r11, rax
	imul	r11, rbx		# r11 = i * n
	shl	r11, 3			# r11 = i * n * 8 (byte offset)
	lea	r11, [r12 + r11]	# r11 = &A[i][0]

	mov	rdi, 0		# j = 0
	.inner1:
	cmp	rdi, rbx
	jge	.inner1_done

	# Load A[i][j] and x[j]
	movsd	xmm1, [r11 + rdi*8]
	movsd	xmm4, [r15 + rdi*8]
	mulsd	xmm1, xmm4
	addsd	xmm0, xmm1

	inc	rdi
	jmp	.inner1
	.inner1_done:

	# Store tmp[i] = accumulator
	movsd	[r14 + rax*8], xmm0

	inc	rax
	jmp	.loop1
	.loop1_done:

	# Loop 2: Compute y[i] = alpha * tmp[i] + beta * (B*x)[i]
	# For each i from 0 to n-1:
	#   bx_i = sum_{j=0}^{n-1} B[i*n + j] * x[j]
	#   y[i] = alpha * tmp[i] + beta * bx_i

	mov	rax, 0		# i = 0
	.loop2:
	cmp	rax, rbx
	jge	.loop2_done

	# Compute row i of B dotted with x
	pxor	xmm0, xmm0		# accumulator for B*x row i

	# B row i base = B + i*n*8
	mov	r11, rax
	imul	r11, rbx		# r11 = i * n
	shl	r11, 3			# r11 = i * n * 8 (byte offset)
	lea	r11, [r13 + r11]	# r11 = &B[i][0]

	mov	rdi, 0		# j = 0
	.inner2:
	cmp	rdi, rbx
	jge	.inner2_done

	# Load B[i][j] and x[j]
	movsd	xmm1, [r11 + rdi*8]
	movsd	xmm4, [r15 + rdi*8]
	mulsd	xmm1, xmm4
	addsd	xmm0, xmm1

	inc	rdi
	jmp	.inner2
	.inner2_done:

	# Now xmm0 = (B*x)[i]
	# Load tmp[i]
	movsd	xmm4, [r14 + rax*8]

	# y[i] = alpha * tmp[i] + beta * (B*x)[i]
	mulsd	xmm4, xmm2		# xmm4 = alpha * tmp[i]
	mulsd	xmm0, xmm3		# xmm0 = beta * (B*x)[i]
	addsd	xmm4, xmm0		# xmm4 = y[i]

	# Store y[i]
	movsd	[r10 + rax*8], xmm4

	inc	rax
	jmp	.loop2
	.loop2_done:

	# Epilogue
	pop	r10
	pop	r11
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	ret

	.size	gesummv, .-gesummv
	.section	.note.GNU-stack,"",@progbits
