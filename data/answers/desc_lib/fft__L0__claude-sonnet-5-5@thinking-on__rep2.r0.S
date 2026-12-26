	.text
	.globl fft
	.type fft, @function
fft:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	movq	%rdi, %r8          # n
	# bits
	xorl	%r9d, %r9d
	movl	$1, %eax
1:	cmpq	%r8, %rax
	jge	2f
	shlq	$1, %rax
	incq	%r9
	jmp	1b
2:
	# bit reversal copy
	xorl	%r10d, %r10d
3:	cmpq	%r8, %r10
	jge	6f
	movq	%r10, %rax
	xorl	%r11d, %r11d
	movq	%r9, %rdi
	testq	%rdi, %rdi
	jz	5f
4:	shrq	$1, %rax
	adcq	%r11, %r11
	decq	%rdi
	jnz	4b
5:	movq	%r10, %rax
	shlq	$4, %rax
	vmovupd	(%rdx,%rax), %xmm0
	shlq	$4, %r11
	vmovupd	%xmm0, (%rcx,%r11)
	incq	%r10
	jmp	3b
6:
	# butterflies
	movq	%r8, %r11
	shrq	$1, %r11           # step
	movl	$2, %r9d           # len
7:	cmpq	%r8, %r9
	jg	14f
	movq	%r9, %r10
	shrq	$1, %r10           # half
	movq	%r11, %rdi
	shlq	$4, %rdi           # tw stride in bytes
	xorl	%eax, %eax         # s
8:	cmpq	%r8, %rax
	jge	13f
	movq	%rax, %r13
	shlq	$4, %r13
	addq	%rcx, %r13         # a
	movq	%r10, %rdx
	shlq	$4, %rdx
	addq	%r13, %rdx         # b
	movq	%rsi, %r12         # tw ptr
	xorl	%ebx, %ebx         # j
9:	cmpq	%r10, %rbx
	jge	12f
	vmovddup	(%r12), %xmm1
	vmovddup	8(%r12), %xmm2
	vmovupd	(%rdx), %xmm3
	vpermilpd	$1, %xmm3, %xmm4
	vmulpd	%xmm1, %xmm3, %xmm5
	vmulpd	%xmm2, %xmm4, %xmm6
	vaddsubpd	%xmm6, %xmm5, %xmm5
	vmovupd	(%r13), %xmm0
	vsubpd	%xmm5, %xmm0, %xmm7
	vaddpd	%xmm5, %xmm0, %xmm0
	vmovupd	%xmm0, (%r13)
	vmovupd	%xmm7, (%rdx)
	addq	$16, %r13
	addq	$16, %rdx
	addq	%rdi, %r12
	incq	%rbx
	jmp	9b
12:	addq	%r9, %rax
	jmp	8b
13:	shlq	$1, %r9
	shrq	$1, %r11
	jmp	7b
14:
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size fft, .-fft
	.section .note.GNU-stack,"",@progbits
