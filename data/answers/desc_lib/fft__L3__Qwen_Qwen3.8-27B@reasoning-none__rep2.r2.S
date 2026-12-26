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
	movq %r9, %rax
	shlq %rax, $4
	leaq (%r14,%rax), %r11
	movapd (%r11), %xmm0
	movq %r10, %rax
	shlq %rax, $4
	leaq (%r15,%rax), %r11
	movapd %xmm0, (%r11)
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
	shrq %rax, %r9
	movq %rax, %r11
	movq $0, %r8
.L_bl:
	movq $0, %r10
.L_in:
	movq %r10, %rax
	imulq %r11, %rax
	shlq %rax, $4
	leaq (%r13,%rax), %r11
	movlpd (%r11), %xmm1
	movhpd 8(%r11), %xmm2
	movq %r8, %r14
	addq %r10, %r14
	shlq %r14, $4
	leaq (%r15,%r14), %r11
	movlpd (%r11), %xmm3
	movhpd 8(%r11), %xmm4
	movq %r14, %rax
	addq %rbp, %rax
	shlq %rax, $4
	leaq (%r15,%rax), %r11
	movlpd (%r11), %xmm5
	movhpd 8(%r11), %xmm6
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
	shlq %r14, $4
	leaq (%r15,%r14), %r11
	movlpd (%r11), %xmm3
	movhpd 8(%r11), %xmm4
	subsd %xmm0, %xmm3
	subsd %xmm5, %xmm4
	movq %r8, %r14
	addq %r10, %r14
	shlq %r14, $4
	leaq (%r15,%r14), %r11
	movlpd %xmm3, (%r11)
	movhpd %xmm4, 8(%r11)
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
