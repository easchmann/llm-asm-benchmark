	.text
	.globl mvt
	.type mvt, @function
mvt:
	# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
	# rdi = n
	# rsi = x1
	# rdx = x2
	# rcx = y_1
	# r8  = y_2
	# r9  = A

	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Save arguments
	movq %rdi, %r15   # r15 = n
	movq %rsi, %r14   # r14 = x1
	movq %rdx, %r13   # r13 = x2
	movq %rcx, %r12   # r12 = y_1
	movq %r8, %rbx    # rbx = y_2
	movq %r9, %r11    # r11 = A

	# Part 1: For each row i, x1[i] += sum_{j=0}^{n-1} A[i][j] * y_1[j]
	xorq %rdi, %rdi
.Lrow_outer:
	cmpq %r15, %rdi
	jge .Lrow_outer_done

	# Compute sum for row rdi
	lea (%r14, %rdi, 8), %rsi
	movsd (%rsi), %xmm0   # xmm0 = x1[i]

	xorq %rdx, %rdx       # j = 0
.Lrow_inner:
	cmpq %r15, %rdx
	jge .Lrow_inner_done

	# Compute index i*n + j
	movq %rdi, %rcx
	mulq %r15, %rcx       # rcx = i * n
	addq %rdx, %rcx       # rcx = i*n + j
	# Load A[i][j]
	movsd (%r11, %rcx, 8), %xmm1
	# Load y_1[j]
	movsd (%r12, %rdx, 8), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0

	incq %rdx
	jmp .Lrow_inner

.Lrow_inner_done:
	movsd %xmm0, (%rsi)

	incq %rdi
	jmp .Lrow_outer

.Lrow_outer_done:
	# Part 2: For each column i, x2[i] += sum_{j=0}^{n-1} A[j][i] * y_2[j]
	xorq %rdi, %rdi
.Lcol_outer:
	cmpq %r15, %rdi
	jge .Lcol_outer_done

	# Compute sum for column rdi
	lea (%r13, %rdi, 8), %rsi
	movsd (%rsi), %xmm0   # xmm0 = x2[i]

	xorq %rdx, %rdx       # j = 0
.Lcol_inner:
	cmpq %r15, %rdx
	jge .Lcol_inner_done

	# A[j][i] is at A + j*n + i
	movq %rdx, %rcx
	mulq %r15, %rcx       # rcx = j * n
	addq %rdi, %rcx       # rcx = j*n + i
	# Load A[j][i]
	movsd (%r11, %rcx, 8), %xmm1
	# Load y_2[j]
	movsd (%rbx, %rdx, 8), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0

	incq %rdx
	jmp .Lcol_inner

.Lcol_inner_done:
	movsd %xmm0, (%rsi)

	incq %rdi
	jmp .Lcol_outer

.Lcol_outer_done:
	# Epilogue
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	movq %rbp, %rsp
	popq %rbp
	ret

	.size mvt, .-mvt
	.section .note.GNU-stack,"",@progbits
