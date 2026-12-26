	.text
	.globl mm3
	.type mm3, @function

.macro MATMUL
	xor %r10, %r10
1:
	cmp %r13, %r10
	jge 9f
	mov %r10, %rbx
	imul %r14, %rbx
	lea (%rdi,%rbx,8), %rbx
	mov %r10, %rbp
	imul %r15, %rbp
	lea (%rsi,%rbp,8), %rbp
	xor %eax, %eax
2:
	cmp %r14, %rax
	jge 3f
	movq $0, (%rbx,%rax,8)
	inc %rax
	jmp 2b
3:
	xor %r11d, %r11d
	mov %rdx, %r12
4:
	cmp %r15, %r11
	jge 8f
	vbroadcastsd (%rbp,%r11,8), %ymm0
	xor %eax, %eax
5:
	lea 4(%rax), %r8
	cmp %r14, %r8
	jg 6f
	vmovupd (%r12,%rax,8), %ymm1
	vmulpd %ymm0, %ymm1, %ymm1
	vaddpd (%rbx,%rax,8), %ymm1, %ymm1
	vmovupd %ymm1, (%rbx,%rax,8)
	add $4, %rax
	jmp 5b
6:
	cmp %r14, %rax
	jge 7f
	vmovsd (%r12,%rax,8), %xmm1
	vmulsd %xmm0, %xmm1, %xmm1
	vaddsd (%rbx,%rax,8), %xmm1, %xmm1
	vmovsd %xmm1, (%rbx,%rax,8)
	inc %rax
	jmp 6b
7:
	lea (%r12,%r14,8), %r12
	inc %r11
	jmp 4b
8:
	inc %r10
	jmp 1b
9:
.endm

mm3:
	push %rbx
	push %rbp
	push %r12
	push %r13
	push %r14
	push %r15
	sub $48, %rsp
	mov %rdi, 0(%rsp)
	mov %rsi, 8(%rsp)
	mov %rdx, 16(%rsp)
	mov %rcx, 24(%rsp)
	mov %r8, 32(%rsp)
	mov %r9, 40(%rsp)

	# E = A*B
	mov 0(%rsp), %r13
	mov 8(%rsp), %r14
	mov 16(%rsp), %r15
	mov 40(%rsp), %rdi
	mov 104(%rsp), %rsi
	mov 112(%rsp), %rdx
	MATMUL

	# F = C*D
	mov 8(%rsp), %r13
	mov 24(%rsp), %r14
	mov 32(%rsp), %r15
	mov 120(%rsp), %rdi
	mov 128(%rsp), %rsi
	mov 136(%rsp), %rdx
	MATMUL

	# G = E*F
	mov 0(%rsp), %r13
	mov 24(%rsp), %r14
	mov 8(%rsp), %r15
	mov 144(%rsp), %rdi
	mov 40(%rsp), %rsi
	mov 120(%rsp), %rdx
	MATMUL

	vzeroupper
	add $48, %rsp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbp
	pop %rbx
	ret
	.size mm3, .-mm3
	.section .note.GNU-stack,"",@progbits
