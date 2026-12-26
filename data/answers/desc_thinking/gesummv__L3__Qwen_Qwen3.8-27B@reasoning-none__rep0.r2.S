# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
#
# System V AMD64 ABI:
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = B
#   rcx = tmp
#   r8  = x
#   r9  = y

	.text
	.globl gesummv
	.type gesummv, @function

gesummv:
	# Save caller's rbp
	push %rbp
	mov %rsp, %rbp

	# Save callee-saved registers we'll modify
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %r11

	# Load arguments into callee-saved registers
	mov %rdi, %rbx        # rbx = n
	mov %rsi, %r12        # r12 = A
	mov %rdx, %r13        # r13 = B
	mov %r8,  %r14        # r14 = x
	mov %r9,  %r15        # r15 = y
	# rcx = tmp (unused)

	# Save alpha and beta in callee-saved xmm registers
	movapd %xmm0, %xmm6   # xmm6 = alpha
	movapd %xmm1, %xmm7   # xmm7 = beta

	# Initialize outer loop counter
	mov $0, %r11          # r11 = i

.Lrow_loop:
	cmp %rbx, %r11
	je .Lrow_loop_done

	# Initialize accumulators for this row
	pxor %xmm2, %xmm2    # xmm2 = sum_A = 0.0
	pxor %xmm3, %xmm3    # xmm3 = sum_B = 0.0

	# Set up pointers to row i of A and B, and start of x
	# &A[i*n]
	mov %r11, %rax
	imul %rbx, %rax
	sal $3, %rax
	add %r12, %rax
	mov %rax, %r10       # r10 = &A[i*n]

	# &B[i*n]
	mov %r11, %rax
	imul %rbx, %rax
	sal $3, %rax
	add %r13, %rax
	mov %rax, %r9        # r9 = &B[i*n]

	# &x[0]
	mov %r14, %r8        # r8 = &x[0]

	# Initialize inner loop counter
	mov $0, %rdi         # rdi = j

.Lcol_loop:
	cmp %rbx, %rdi
	je .Lcol_loop_done

	# Load A[i*n+j], B[i*n+j], x[j]
	movsd (%r10), %xmm4   # xmm4 = A[i*n + j]
	movsd (%r9),  %xmm5   # xmm5 = B[i*n + j]
	movsd (%r8),  %xmm1   # xmm1 = x[j]

	# sum_A += A[i*n+j] * x[j]
	mulsd %xmm1, %xmm4
	addsd %xmm4, %xmm2

	# sum_B += B[i*n+j] * x[j]
	mulsd %xmm1, %xmm5
	addsd %xmm5, %xmm3

	# Advance pointers
	add $8, %r10
	add $8, %r9
	add $8, %r8

	inc %rdi
	jmp .Lcol_loop

.Lcol_loop_done:
	# y[i] = alpha * sum_A + beta * sum_B
	movapd %xmm6, %xmm0   # xmm0 = alpha
	movapd %xmm7, %xmm1   # xmm1 = beta

	mulsd %xmm0, %xmm2    # xmm2 = alpha * sum_A
	mulsd %xmm1, %xmm3    # xmm3 = beta * sum_B
	addsd %xmm3, %xmm2    # xmm2 = alpha*sum_A + beta*sum_B

	# Store to y[i]
	mov %r11, %rax
	sal $3, %rax
	add %r15, %rax
	movsd %xmm2, (%rax)

	inc %r11
	jmp .Lrow_loop

.Lrow_loop_done:
	# Restore callee-saved registers
	pop %r11
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret

	.size gesummv, .-gesummv
