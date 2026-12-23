	.text
	.globl mvt
	.type mvt, @function

mvt:
	# System V ABI:
	#   %rdi = n
	#   %rsi = x1 (double*)
	#   %rdx = x2 (double*)
	#   %rcx = y_1 (const double*)
	#   %r8  = y_2 (const double*)
	#   %r9  = A (const double*)

	pushq  %rbx
	pushq  %r12
	pushq  %r13
	pushq  %r14
	pushq  %r15
	pushq  %r11
	subq   $8, %rsp

	movq   %rdi, %r12        # r12 = n
	movq   %rsi, %r13        # r13 = x1
	movq   %rdx, %r14        # r14 = x2
	movq   %rcx, %r15        # r15 = y_1
	movq   %r8,  %rbx        # rbx = y_2
	movq   %r9,  %r11        # r11 = A

	# First loop: x1[i] += A[i*n+j] * y_1[j]
	movq   $0, %rcx          # i = 0

.Louter1:
	cmpq   %r12, %rcx
	jge    .Ldone1

	# i is in %rcx
	# Compute A_row_base = A + i*n*8
	movq   %rcx, %rax
	imulq  %r12, %rax
	salq   $3, %rax
	addq   %r11, %rax        # rax = &A[i*n]

	# Load x1[i]
	movq   %rcx, %rdx
	salq   $3, %rdx
	addq   %r13, %rdx        # rdx = &x1[i]
	movsd  (%rdx), %xmm0     # xmm0 = x1[i]

	movq   $0, %rdi          # j = 0

.Linner1:
	cmpq   %r12, %rdi
	jge    .Ldone_inner1

	# A[i*n + j]: offset from A_row_base is j*8
	movq   %rdi, %rsi
	salq   $3, %rsi
	addq   %rax, %rsi        # rsi = &A[i*n+j]
	movsd  (%rsi), %xmm1     # xmm1 = A[i*n+j]

	# y_1[j]
	movq   %rdi, %rsi
	salq   $3, %rsi
	addq   %r15, %rsi        # rsi = &y_1[j]
	movsd  (%rsi), %xmm2     # xmm2 = y_1[j]

	mulsd  %xmm2, %xmm1
	addsd  %xmm1, %xmm0

	addq   $1, %rdi
	jmp    .Linner1

.Ldone_inner1:
	# Store x1[i] = xmm0
	movq   %rcx, %rdx
	salq   $3, %rdx
	addq   %r13, %rdx        # rdx = &x1[i]
	movsd  %xmm0, (%rdx)

	addq   $1, %rcx
	jmp    .Louter1

.Ldone1:
	# Second loop: x2[i] += A[j*n+i] * y_2[j]
	movq   $0, %rcx          # i = 0

.Louter2:
	cmpq   %r12, %rcx
	jge    .Ldone2

	# Load x2[i]
	movq   %rcx, %rdx
	salq   $3, %rdx
	addq   %r14, %rdx        # rdx = &x2[i]
	movsd  (%rdx), %xmm0     # xmm0 = x2[i]

	movq   $0, %rdi          # j = 0

.Linner2:
	cmpq   %r12, %rdi
	jge    .Ldone_inner2

	# A[j*n + i]
	movq   %rdi, %rax
	imulq  %r12, %rax
	# Now rax = j*n, add i to get j*n+i
	addq   %rcx, %rax
	# Multiply by 8 for byte offset
	salq   $3, %rax
	addq   %r11, %rax        # rax = &A[j*n+i]
	movsd  (%rax), %xmm1     # xmm1 = A[j*n+i]

	# y_2[j]
	movq   %rdi, %rsi
	salq   $3, %rsi
	addq   %rbx, %rsi        # rsi = &y_2[j]
	movsd  (%rsi), %xmm2     # xmm2 = y_2[j]

	mulsd  %xmm2, %xmm1
	addsd  %xmm1, %xmm0

	addq   $1, %rdi
	jmp    .Linner2

.Ldone_inner2:
	# Store x2[i]
	movq   %rcx, %rdx
	salq   $3, %rdx
	addq   %r14, %rdx        # rdx = &x2[i]
	movsd  %xmm0, (%rdx)

	addq   $1, %rcx
	jmp    .Louter2

.Ldone2:
	addq   $8, %rsp
	popq   %r11
	popq   %r15
	popq   %r14
	popq   %r13
	popq   %r12
	popq   %rbx
	ret
	.size mvt, .-mvt
