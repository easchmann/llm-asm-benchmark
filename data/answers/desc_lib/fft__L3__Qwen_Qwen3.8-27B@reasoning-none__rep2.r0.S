	.text
	.globl fft
	.type fft, @function

fft:
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %rbp
	movq %rdi, %r12
	movq %rsi, %r13
	movq %rdx, %r14
	movq %rcx, %r15
	cmpq $1, %r12
	je .L_n1
	movapd (%r14), %xmm0
	movapd %xmm0, (%r15)
	jmp .L_ret
.L_n1:
	movq %r12, %rax
	xorq %rbx, %rbx
.L_cl:
	shrq $1, %rax
	incq %rbx
	testq %rax, %rax
	jnz .L_cl
	movq $0, %r9
.L_br:
	movq %r9, %rax
	xorq %r10, %r10
	movq %rbx, %rcx
.L_bri:
	shrq $1, %rax
	rolq $1, %r10
	decq %rcx
	jnz .L_bri
	leaq 0(,%r9,16)(%r14), %rax
	movapd (%rax), %xmm0
	leaq 0(,%r10,16)(%r15), %rax
	movapd %xmm0, (%rax)
	incq %r9
	cmpq %r12, %r9
	jne .L_br
	movq $1, %r9
.L_st:
	leaq -1(%r9), %rax
	movq $1, %r10
	shlq %rax, %r10
	movq %r10, %rbp
	shlq $1, %r10
	movq %r12, %rax
	shrq %r9, %rax
	movq %rax, %r11
	movq $0, %r8
.L_bl:
	movq $0, %r10
.L_in:
	movq %r10, %rax
	mulq %r11, %rax
	leaq 0(,%rax,16)(%r13), %rax
	movlpd (%rax), %xmm1
	movhpd (%rax), %xmm2
	movq %r8, %r14
	addq %r10, %r14
	leaq 0(,%r14,16)(%r15), %rax
	movlpd (%rax), %xmm3
	movhpd (%rax), %xmm4
	movq %r14, %rax
	addq %rbp, %rax
	leaq 0(,%rax,16)(%r15), %rax
	movlpd (%rax), %xmm5
	movhpd (%rax), %xmm6
	movsd %xmm5, %xmm0
	movsd %xmm6, %xmm7
	mulsd %xmm1, %xmm0
	mulsd %xmm2, %xmm7
	subsd %xmm7, %xmm0
	mulsd %xmm2, %xmm5
	movsd %xmm6, %xmm7
	mulsd %xmm1, %xmm7
	addsd %xmm7, %xmm5
	addsd %xmm0, %xmm3
	addsd %xmm5, %xmm4
	movq %r8, %r14
	addq %r10, %r14
	leaq 0(,%r14,16)(%r15), %rax
	movlpd (%rax), %xmm3
	movhpd (%rax), %xmm4
	subsd %xmm0, %xmm3
	subsd %xmm5, %xmm4
	movq %r8, %r14
	addq %r10, %r14
	leaq 0(,%r14,16)(%r15), %rax
	movlpd %xmm3, (%rax)
	movhpd %xmm4, 8(%rax)
	addq $1, %r10
	cmpq %rbp, %r10
	jne .L_in
	movq %rbp, %rax
	shlq $1, %rax
	addq %rax, %r8
	cmpq %r12, %r8
	jne .L_bl
	incq %r9
	cmpq %rbx, %r9
	jle .L_st
.L_ret:
	popl %rbp
	popl %r15
	popl %r14
	popl %r13
	popl %r12
	popl %rbx
	ret
	.size fft, .-fft
