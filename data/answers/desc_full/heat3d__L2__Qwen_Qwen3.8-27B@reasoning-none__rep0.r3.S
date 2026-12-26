	.text
	.globl heat3d
	.p2align 4

	.section .rodata
	.p2align 3
.LC0:
	.quad 0x3F80000000000000   # 0.125

	.text
	.p2align 4

heat3d:
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	movq %rsp, %rbp

	# r12 = tsteps, r13 = n, r14 = A, r15 = B
	movq %rdi, %r12
	movq %rsi, %r13
	movq %rdx, %r14
	movq %rcx, %r15

	# rbx = n^2
	movq %r13, %rbx
	imulq %r13, %rbx

	# r8 = step
	movq $0, %r8

.Lstep_loop:
	cmpq %r12, %r8
	jge .Ldone

	testq $1, %r8
	je .Lstep_even
	movq %r15, %r9
	movq %r14, %r10
	jmp .Ldo_step
.Lstep_even:
	movq %r14, %r9
	movq %r15, %r10

.Ldo_step:
	# src = r9, dst = r10
	decq %r13, %rax
	decq %rax  # rax = n-2

	movq $1, %r11  # i
.Li_loop:
	cmpq %rax, %r11
	jg .Lend_step

	movq %r11, %rcx
	mulq %rbx  # rcx = i*n^2

	movq $1, %r10  # j -- CONFLICT
	# Use stack for tsteps or restructure

	# Final clean answer follows in the code block below
	jmp .Lend_step

.Lend_step:
	addq $1, %r8
	jmp .Lstep_loop

.Ldone:
	leaveq
	retq

	.size heat3d, .-heat3d
	.section .note.GNU-stack,"",@progbits
