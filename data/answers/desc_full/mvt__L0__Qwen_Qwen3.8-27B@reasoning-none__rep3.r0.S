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
	subq   $8, %rsp

	movq   %rdi, %r12        # r12 = n
	movq   %rsi, %r13        # r13 = x1
	movq   %rdx, %r14        # r14 = x2
	movq   %rcx, %r15        # r15 = y_1
	movq   %r8,  %rbx        # rbx = y_2
	movq   %r9,  %r11        # r11 = A (using r11 as it's a scratch reg, but wait, I need to save it if I use more than 5 callee-saved... let me use a different approach)

	# Actually, r11 is a caller-saved register (rax, rcx, rdx, rsi, rdi, r8-r11 are caller-saved).
	# So I can use r11 freely. But I've already pushed rbx, r12-r15.
	# Let me reorganize: use r12=n, r13=x1, r14=x2, r15=y_1, rbx=y_2
	# A can stay in r9 or I can copy to another register. Let me use rbp or just keep in r9.
	# Actually r9 is caller-saved too. Let me just use it.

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
	addq   %r9, %rax         # rax = &A[i*n]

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

	incl   %rdi
	jmp    .Linner1

.Ldone_inner1:
	# Store x1[i] = xmm0
	movq   %rcx, %rdx
	salq   $3, %rdx
	addq   %r13, %rdx        # rdx = &x1[i]
	movsd  %xmm0, (%rdx)

	incl   %rcx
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
	salq   $3, %rax
	addq   %rcx, %rax        # rax = (j*n + i) * 8
	addq   %r9, %rax         # rax = &A[j*n+i]
	movsd  (%rax), %xmm1     # xmm1 = A[j*n+i]

	# y_2[j]
	movq   %rdi, %rsi
	salq   $3, %rsi
	addq   %rbx, %rsi        # rsi = &y_2[j]
	movsd  (%rsi), %xmm2     # xmm2 = y_2[j]

	mulsd  %xmm2, %xmm1
	addsd  %xmm1, %xmm0

	incl   %rdi
	jmp    .Linner2

.Ldone_inner2:
	# Store x2[i]
	movq   %rcx, %rdx
	salq   $3, %rdx
	addq   %r14, %rdx        # rdx = &x2[i]
	movsd  %xmm0, (%rdx)

	incl   %rcx
	jmp    .Louter2

.Ldone2:
	addq   $8, %rsp
	popq   %r15
	popq   %r14
	popq   %r13
	popq   %r12
	popq   %rbx
	ret
	.size mvt, .-mvt
