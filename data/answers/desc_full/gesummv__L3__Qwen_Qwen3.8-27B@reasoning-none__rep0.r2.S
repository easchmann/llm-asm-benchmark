	.globl gesummv
	.text
	.align 16
gesummv:
	# void gesummv(long n, double alpha, double beta,
	#               const double *A, const double *B, double *tmp,
	#               const double *x, double *y)
	#
	# System V AMD64 ABI:
	#   %rdi = n
	#   %xmm0 = alpha
	#   %xmm1 = beta
	#   %rsi = A
	#   %rdx = B
	#   %rcx = tmp
	#   %r8  = x
	#   %r9  = y
	#
	# We compute:
	#   For each row i:
	#     dot_A = sum_{j=0}^{n-1} A[i*n+j] * x[j]
	#     dot_B = sum_{j=0}^{n-1} B[i*n+j] * x[j]
	#     y[i] = alpha * dot_A + beta * dot_B
	#
	# We can skip storing to tmp since we don't need to read it back.

	push %rbp
	movq %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %r10
	push %r11
	push %r9

	# Save arguments in callee-saved registers
	movq %rdi, %r12        # n
	movq %rsi, %r13        # A
	movq %rdx, %r14        # B
	movq %rcx, %r15        # tmp (not used)
	movq %r8,  %r10        # x
	movq %r9,  %r11        # y

	# Save alpha and beta on stack
	movsd %xmm0, -8(%rbp)   # alpha
	movsd %xmm1, -16(%rbp)  # beta

	movq $0, %rax           # i = 0 (row index)

.Lrow_loop:
	cmpq %r12, %rax
	jge .Ldone

	# For row i, compute dot product of A[i,*] and x
	# Compute base address of row i of A: A + i*n*8
	movq %rax, %rbx
	imulq %r12, %rbx
	shlq $3, %rbx             # *8
	addq %r13, %rbx           # rbx = &A[i*n]

	# Compute dot product: sum_{j=0}^{n-1} A[i*n+j] * x[j]
	# Simple scalar loop
	movapd %xmm0, %xmm0     # clear accumulator xmm0
	movq %rbx, %rcx         # ptr_A_row
	movq %r10, %rdx         # ptr_x
	movq %r12, %rsi         # j count

.Linner_A:
	testq %rsi, %rsi
	jz  .Linner_A_done
	movsd  0(%rcx), %xmm1
	mulsd  0(%rdx), %xmm1
	addsd  %xmm1, %xmm0
	addq $8, %rcx
	addq $8, %rdx
	decq %rsi
	jmp .Linner_A

.Linner_A_done:
	# %xmm0 now holds dot(A[i,*], x)
	movsd %xmm0, -24(%rbp)   # save dot_A

	# Now compute dot product of B[i,*] and x
	movq %rax, %rbx
	imulq %r12, %rbx
	shlq $3, %rbx             # *8
	addq %r14, %rbx           # rbx = &B[i*n]

	movapd %xmm1, %xmm1     # clear accumulator xmm1
	movq %rbx, %rcx         # ptr_B_row
	movq %r10, %rdx         # ptr_x
	movq %r12, %rsi         # j count

.Linner_B:
	testq %rsi, %rsi
	jz  .Linner_B_done
	movsd  0(%rcx), %xmm2
	mulsd  0(%rdx), %xmm2
	addsd  %xmm2, %xmm1
	addq $8, %rcx
	addq $8, %rdx
	decq %rsi
	jmp .Linner_B

.Linner_B_done:
	# %xmm1 now holds dot(B[i,*], x)

	# Compute y[i] = alpha * dot_A + beta * dot_B
	movsd -24(%rbp), %xmm0   # dot_A
	movsd -8(%rbp), %xmm2    # alpha
	mulsd %xmm2, %xmm0       # alpha * dot_A

	movsd -16(%rbp), %xmm2   # beta
	mulsd %xmm1, %xmm2       # beta * dot_B

	addsd %xmm2, %xmm0       # alpha*dot_A + beta*dot_B

	# Store to y[i]
	movq %rax, %rbx
	shlq $3, %rbx            # i*8
	addq %r11, %rbx          # &y[i]
	movsd %xmm0, (%rbx)

	# Increment i
	incq %rax
	jmp .Lrow_loop

.Ldone:
	popq %r9
	popq %r11
	popq %r10
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	movq %rbp, %rsp
	popq %rbp
	ret
