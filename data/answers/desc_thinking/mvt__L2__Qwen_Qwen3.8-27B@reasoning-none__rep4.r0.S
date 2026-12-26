	.text
	.globl mvt
	.type mvt, @function
mvt:
	pushq  %rbp
	movq   %rsp, %rbp
	pushq  %rbx
	pushq  %r12
	pushq  %r13
	pushq  %r14
	pushq  %r15
	pushq  %r10
	pushq  %r11

	movq   %rdi, %r12
	movq   %rsi, %r13
	movq   %rdx, %r14
	movq   %rcx, %r15
	# r8 = y_2, r9 = A

	movq   $0, %rax

.Louter:
	cmpq   %r12, %rax
	jge    .Ldone

	movq   %rax, %r10

	# x1[i] += dot(A[i], y_1)
	movq   %r12, %rcx
	movq   $0, %rdi
	movapd %xmm0, %xmm0

.Lx1_dot:
	cmpq   $0, %rcx
	jle    .Lx1_dot_done
	movq   %r10, %r11
	imulq  %r12, %r11
	addq   %rdi, %r11
	addq   %r9, %r11
	movsd  (%r11), %xmm1
	movsd  (%r15, %rdi, 8), %xmm2
	mulpd  %xmm2, %xmm1
	addpd  %xmm1, %xmm0
	incq   %rdi
	decq   %rcx
	jmp    .Lx1_dot
.Lx1_dot_done:
	addsd  (%r13, %rax, 8), %xmm0
	movsd  %xmm0, (%r13, %rax, 8)

	# x2[i] += dot(col_i(A), y_2)
	movq   %r12, %rcx
	movq   $0, %rdi
	movapd %xmm0, %xmm0

.Lx2_dot:
	cmpq   $0, %rcx
	jle    .Lx2_dot_done
	movq   %rdi, %r11
	imulq  %r12, %r11
	addq   %r10, %r11
	addq   %r9, %r11
	movsd  (%r11), %xmm1
	movsd  (%r8, %rdi, 8), %xmm2
	mulpd  %xmm2, %xmm1
	addpd  %xmm1, %xmm0
	incq   %rdi
	decq   %rcx
	jmp    .Lx2_dot
.Lx2_dot_done:
	addsd  (%r14, %rax, 8), %xmm0
	movsd  %xmm0, (%r14, %rax, 8)

	incq   %rax
	jmp    .Louter

.Ldone:
	popq   %r11
	popq   %r10
	popq   %r15
	popq   %r14
	popq   %r13
	popq   %r12
	popq   %rbx
	popq   %rbp
	ret

	.size mvt, .-mvt
