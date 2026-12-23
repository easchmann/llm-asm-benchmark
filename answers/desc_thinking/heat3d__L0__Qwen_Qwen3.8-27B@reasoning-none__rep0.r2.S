	.text
	.globl heat3d
	.type heat3d, @function

heat3d:
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r10
	pushq %r11
	pushq %r8
	subq $16, %rsp

	movq %rdi, %r14
	movq %rsi, %r15
	movq %rdx, %r12
	movq %rcx, %r13

	movq %r15, %rax
	imulq %r15, %rax
	movq %rax, %r8

	movq %r15, %rbx
	decq %rbx

	movq %r8, %rax
	salq $3, %rax
	movq %rax, -8(%rbp)
	movq %r15, %rax
	salq $3, %rax
	movq %rax, -16(%rbp)

.Ltloop:
	cmpq $0, %r14
	jle .Ldone

	movq $1, %r9
.Li1:
	cmpq %rbx, %r9
	jge .Lph2

	movq $1, %r10
.Lj1:
	cmpq %rbx, %r10
	jge .Lni1

	movq $1, %r11
.Lk1:
	cmpq %rbx, %r11
	jge .Lnj1

	movq %r9, %rax
	imulq %r8, %rax
	movq %r10, %rcx
	imulq %r15, %rcx
	addq %rcx, %rax
	addq %r11, %rax
	salq $3, %rax

	movsd (%r12, %rax), %xmm2
	movsd %xmm2, %xmm3

	movq -8(%rbp), %rcx
	addq %rcx, %rax
	movsd (%r12, %rax), %xmm4
	subq %rcx, %rax
	subq %rcx, %rax
	movsd (%r12, %rax), %xmm5
	addq %rcx, %rax

	movq -16(%rbp), %rcx
	addq %rcx, %rax
	movsd (%r12, %rax), %xmm6
	subq %rcx, %rax
	subq %rcx, %rax
	movsd (%r12, %rax), %xmm7
	addq %rcx, %rax

	addq $8, %rax
	movsd (%r12, %rax), %xmm0
	subq $8, %rax
	subq $8, %rax
	movsd (%r12, %rax), %xmm1
	addq $8, %rax

	addsd %xmm5, %xmm4
	addsd %xmm6, %xmm4
	addsd %xmm7, %xmm4
	addsd %xmm0, %xmm4
	addsd %xmm1, %xmm4

	mulsd .Lc0125(%rip), %xmm4
	movsd %xmm3, %xmm0
	mulsd .Lc025(%rip), %xmm0
	addsd %xmm0, %xmm4

	movsd %xmm4, (%r13, %rax)

.Lnk1:
	addq $1, %r11
	jmp .Lk1
.Lnj1:
	addq $1, %r10
	jmp .Lj1
.Lni1:
	addq $1, %r9
	jmp .Li1

.Lph2:
	movq $1, %r9
.Li2:
	cmpq %rbx, %r9
	jge .Lnt

	movq $1, %r10
.Lj2:
	cmpq %rbx, %r10
	jge .Lni2

	movq $1, %r11
.Lk2:
	cmpq %rbx, %r11
	jge .Lnj2

	movq %r9, %rax
	imulq %r8, %rax
	movq %r10, %rcx
	imulq %r15, %rcx
	addq %rcx, %rax
	addq %r11, %rax
	salq $3, %rax

	movsd (%r13, %rax), %xmm2
	movsd %xmm2, %xmm3

	movq -8(%rbp), %rcx
	addq %rcx, %rax
	movsd (%r13, %rax), %xmm4
	subq %rcx, %rax
	subq %rcx, %rax
	movsd (%r13, %rax), %xmm5
	addq %rcx, %rax

	movq -16(%rbp), %rcx
	addq %rcx, %rax
	movsd (%r13, %rax), %xmm6
	subq %rcx, %rax
	subq %rcx, %rax
	movsd (%r13, %rax), %xmm7
	addq %rcx, %rax

	addq $8, %rax
	movsd (%r13, %rax), %xmm0
	subq $8, %rax
	subq $8, %rax
	movsd (%r13, %rax), %xmm1
	addq $8, %rax

	addsd %xmm5, %xmm4
	addsd %xmm6, %xmm4
	addsd %xmm7, %xmm4
	addsd %xmm0, %xmm4
	addsd %xmm1, %xmm4

	mulsd .Lc0125(%rip), %xmm4
	movsd %xmm3, %xmm0
	mulsd .Lc025(%rip), %xmm0
	addsd %xmm0, %xmm4

	movsd %xmm4, (%r12, %rax)

.Lnk2:
	addq $1, %r11
	jmp .Lk2
.Lnj2:
	addq $1, %r10
	jmp .Lj2
.Lni2:
	addq $1, %r9
	jmp .Li2

.Lnt:
	decq %r14
	jmp .Ltloop

.Ldone:
	leave
	ret

	.section .rodata
	.align 8
.Lc0125:
	.double 0.125
.Lc025:
	.double 0.25

	.section .note.GNU-stack,"",@progbits
