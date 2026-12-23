	.text
	.globl heat3d
	.type heat3d, @function

heat3d:
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15

	mov %rdi, %r10
	mov %rsi, %r11
	mov %rdx, %r13
	mov %rcx, %r14

	mov %r11, %rax
	imul %r11, %rax
	mov %rax, %r12

	mov %r11, %r15
	shl $3, %r15

	movq $0, %r8

.Ltstep:
	movq $1, %r9
.Li_a:
	movq $1, %rcx
.Lj_a:
	movq $1, %rdx
.Lk_a:
	mov %r9, %rax
	imul %r11, %rax
	add %rcx, %rax
	imul %r11, %rax
	add %rdx, %rax
	mov %rax, %rbx

	leaq (%r13, %rax, 8), %r12
	movsd 0(%r12), %xmm0
	movsd -8(%r12), %xmm1
	movsd 8(%r12), %xmm2
	movsd %xmm0, %xmm3
	addsd %xmm0, %xmm3
	subsd %xmm3, %xmm1
	addsd %xmm2, %xmm1

	mov %r15, %rax
	leaq -(%rax)(%r12), %rax
	movsd (%rax), %xmm2
	leaq (%r15)(%r12), %rax
	movsd (%rax), %xmm3
	movsd %xmm0, %xmm4
	addsd %xmm0, %xmm4
	subsd %xmm4, %xmm2
	addsd %xmm3, %xmm2

	mov %r12, %rax
	imul $8, %rax
	leaq -(%rax)(%r12), %rax
	movsd (%rax), %xmm3
	leaq (%rax)(%r12), %rax
	movsd (%rax), %xmm4
	movsd %xmm0, %xmm5
	addsd %xmm0, %xmm5
	subsd %xmm5, %xmm3
	addsd %xmm4, %xmm3

	addsd %xmm2, %xmm1
	addsd %xmm3, %xmm1

	movsd .L0125(%rip), %xmm2
	mulsd %xmm1, %xmm2
	addsd %xmm0, %xmm2

	movsd %xmm2, (%r14, %rbx, 8)

	inc %rdx
	mov %r11, %rax
	dec %rax
	cmp %rdx, %rax
	jg .Lk_a
	jmp .Lj_a_done

.Lj_a_done:
	inc %rcx
	mov %r11, %rax
	dec %rax
	cmp %rcx, %rax
	jg .Lj_a
	jmp .Li_a_done

.Li_a_done:
	movq $1, %r9
.Li_b:
	movq $1, %rcx
.Lj_b:
	movq $1, %rdx
.Lk_b:
	mov %r9, %rax
	imul %r11, %rax
	add %rcx, %rax
	imul %r11, %rax
	add %rdx, %rax
	mov %rax, %rbx

	leaq (%r14, %rax, 8), %r12
	movsd 0(%r12), %xmm0
	movsd -8(%r12), %xmm1
	movsd 8(%r12), %xmm2
	movsd %xmm0, %xmm3
	addsd %xmm0, %xmm3
	subsd %xmm3, %xmm1
	addsd %xmm2, %xmm1

	mov %r15, %rax
	leaq -(%rax)(%r12), %rax
	movsd (%rax), %xmm2
	leaq (%r15)(%r12), %rax
	movsd (%rax), %xmm3
	movsd %xmm0, %xmm4
	addsd %xmm0, %xmm4
	subsd %xmm4, %xmm2
	addsd %xmm3, %xmm2

	mov %r12, %rax
	imul $8, %rax
	leaq -(%rax)(%r12), %rax
	movsd (%rax), %xmm3
	leaq (%rax)(%r12), %rax
	movsd (%rax), %xmm4
	movsd %xmm0, %xmm5
	addsd %xmm0, %xmm5
	subsd %xmm5, %xmm3
	addsd %xmm4, %xmm3

	addsd %xmm2, %xmm1
	addsd %xmm3, %xmm1

	movsd .L0125(%rip), %xmm2
	mulsd %xmm1, %xmm2
	addsd %xmm0, %xmm2

	movsd %xmm2, (%r13, %rbx, 8)

	inc %rdx
	mov %r11, %rax
	dec %rax
	cmp %rdx, %rax
	jg .Lk_b
	jmp .Lj_b_done

.Lj_b_done:
	inc %rcx
	mov %r11, %rax
	dec %rax
	cmp %rcx, %rax
	jg .Lj_b
	jmp .Li_b_done

.Li_b_done:
	inc %r8
	cmp %r10, %r8
	jb .Ltstep

	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret

	.section .rodata
	.align 8
.L0125:
	.quad 0x3FC0000000000000

	.size heat3d, .-heat3d
