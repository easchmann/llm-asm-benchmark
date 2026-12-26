	.text
	.globl atax
	.type atax, @function
atatax:
	push %rbp
	mov %rsp, %rbp
	push %r12
	push %r13
	push %r14
	push %r15
	push %rbx
	push %r11
	push %r10
	sub $8, %rsp

	# rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
	mov %rdi, %r12
	mov %rsi, %r13
	mov %rdx, %r14
	mov %rcx, %r15
	mov %r8, %rbx
	mov %r9, %r11

	# tmp = A * x
	movq $0, %r10
.Ltmp_i:
	cmpq %r12, %r10
	je .Ltmp_done
	movq %r10, %rax
	imulq %r13, %rax
	lea (%r14, %rax, 8), %rax
	movsd (%rax), %xmm0
	movsd (%r15), %xmm1
	mulsd %xmm1, %xmm0
	movsd %xmm0, %xmm2
	movq $1, %rcx
.Ltmp_dot:
	cmpq %r13, %rcx
	jge .Ltmp_dot_done
	movsd (%rax, %rcx, 8), %xmm0
	movsd (%r15, %rcx, 8), %xmm1
	mulsd %xmm1, %xmm0
	addsd %xmm0, %xmm2
	incq %rcx
	jmp .Ltmp_dot
.Ltmp_dot_done:
	movsd %xmm2, (%r11, %r10, 8)
	incq %r10
	jmp .Ltmp_i
.Ltmp_done:

	# y = A^T * tmp
	movq $0, %r10
.Ly_j:
	cmpq %r13, %r10
	je .Ly_done
	movsd (%r11), %xmm0
	movsd (%r14), %xmm1
	mulsd %xmm1, %xmm0
	movsd %xmm0, %xmm2
	movq $1, %rcx
.Ly_inner:
	cmpq %r12, %rcx
	jge .Ly_inner_done
	movq %rcx, %rax
	imulq %r13, %rax
	addq %r10, %rax
	lea (%r14, %rax, 8), %rax
	movsd (%rax), %xmm0
	movsd (%r11, %rcx, 8), %xmm1
	mulsd %xmm1, %xmm0
	addsd %xmm0, %xmm2
	incq %rcx
	jmp .Ly_inner
.Ly_inner_done:
	movsd %xmm2, (%rbx, %r10, 8)
	incq %r10
	jmp .Ly_j
.Ly_done:

	add $8, %rsp
	pop %r10
	pop %r11
	pop %rbx
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbp
	ret

	.size atax, .-atatax
