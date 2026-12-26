	.file	"hand_cg.c"
	.text
	.globl	cg
	.type	cg, @function
cg:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx
	movq	%rdi, %rbx
	movq	%rdi, -56(%rsp)
	movq	%rsi, %r14
	movq	%rsi, -72(%rsp)
	movq	%rdx, %r10
	movq	%rcx, %rdi
	movq	%r8, %rcx
	movq	%r9, %rax
	movq	56(%rsp), %rsi
	movq	%rbx, %rdx
	imulq	%r14, %rdx
	imulq	%r10, %rdx
	movq	%rdx, -64(%rsp)
	salq	$3, %rdx
	leaq	(%rsi,%rdx), %r14
	movq	%r14, -40(%rsp)
	leaq	(%r14,%rdx), %r8
	testq	%rbx, %rbx
	jle	.L3
	movq	-72(%rsp), %r11
	movq	%r11, %rbx
	imulq	%r10, %rbx
	movq	%rbx, -32(%rsp)
	movq	%rbx, %r9
	negq	%r9
	leaq	(%rax,%r9,8), %r13
	leaq	(%rax,%rbx,8), %r14
	movq	%r10, %r9
	negq	%r9
	leaq	(%rax,%r9,8), %r12
	leaq	(%rax,%r10,8), %r15
	movq	$0, -48(%rsp)
	movl	$0, %r9d
	vmovsd	.LC1(%rip), %xmm1
	movq	-56(%rsp), %rbx
	subq	$1, %rbx
	subq	$1, %r11
	leaq	-1(%r10), %rbp
	movq	%rdx, -24(%rsp)
	movq	%rdi, -16(%rsp)
	movq	%rcx, -8(%rsp)
	movq	%rsi, 56(%rsp)
	jmp	.L14
.L11:
	addq	$1, %r9
	movq	-32(%rsp), %rsi
	addq	%rsi, -48(%rsp)
	cmpq	%r9, -56(%rsp)
	je	.L78
.L14:
	movq	-48(%rsp), %rdi
	movl	$0, %esi
	cmpq	$0, -72(%rsp)
	jg	.L17
	jmp	.L11
.L78:
	movq	-24(%rsp), %rdx
	movq	-16(%rsp), %rdi
	movq	-8(%rsp), %rcx
	movq	56(%rsp), %rsi
.L3:
	movl	$0, %r9d
	vxorpd	%xmm3, %xmm3, %xmm3
	cmpq	$0, -64(%rsp)
	jle	.L16
.L15:
	vmovsd	(%rcx,%r9,8), %xmm0
	vsubsd	(%r8,%r9,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%r9,8)
	movq	-40(%rsp), %rbx
	vmovsd	%xmm0, (%rbx,%r9,8)
	addq	$1, %r9
	cmpq	%r9, -64(%rsp)
	jne	.L15
	movq	%rsi, %r9
	leaq	(%rdx,%rsi), %r11
	vxorpd	%xmm3, %xmm3, %xmm3
.L18:
	vmovsd	(%r9), %xmm0
	vmulsd	%xmm0, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm3, %xmm3
	addq	$8, %r9
	cmpq	%r11, %r9
	jne	.L18
.L16:
	testq	%rdi, %rdi
	js	.L45
	movq	-72(%rsp), %rbx
	imulq	%r10, %rbx
	movq	%rbx, -48(%rsp)
	addq	$1, %rdi
	movq	%rdi, -32(%rsp)
	movq	%rbx, %rdi
	negq	%rdi
	movq	-40(%rsp), %rcx
	leaq	(%rcx,%rdi,8), %r12
	leaq	(%rcx,%rbx,8), %r13
	movq	%r10, %rdi
	negq	%rdi
	leaq	(%rcx,%rdi,8), %rbp
	leaq	(%rcx,%r10,8), %r15
	leaq	(%rdx,%rsi), %r14
	movq	$0, -40(%rsp)
	vmovsd	.LC1(%rip), %xmm1
	movq	-56(%rsp), %rbx
	leaq	-1(%rbx), %r9
	leaq	-1(%r10), %rbx
	movq	%r14, -24(%rsp)
	movq	%rax, %r14
	movq	%rsi, %rax
	movq	-64(%rsp), %rsi
	jmp	.L20
.L72:
	movq	-64(%rsp), %rdx
.L28:
	addq	$1, %rdi
	movq	-48(%rsp), %rax
	addq	%rax, %rdx
	cmpq	%rdi, -56(%rsp)
	je	.L79
.L31:
	movq	%rdx, %r14
	movl	$0, %esi
	cmpq	$0, -72(%rsp)
	jle	.L28
	movq	%rdx, -64(%rsp)
	jmp	.L34
.L79:
	movq	-16(%rsp), %rsi
	movq	-8(%rsp), %r14
	movq	56(%rsp), %rax
.L38:
	vxorpd	%xmm0, %xmm0, %xmm0
	movl	$0, %edx
	vmovapd	%xmm0, %xmm2
	testq	%rsi, %rsi
	jle	.L33
	.p2align 5
.L32:
	vmovsd	(%rcx,%rdx,8), %xmm2
	vmulsd	(%r8,%rdx,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	addq	$1, %rdx
	cmpq	%rdx, %rsi
	jne	.L32
	vdivsd	%xmm0, %xmm3, %xmm0
	movl	$0, %edx
	.p2align 6
.L35:
	vmulsd	(%rcx,%rdx,8), %xmm0, %xmm2
	vaddsd	(%r14,%rdx,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r14,%rdx,8)
	vmulsd	(%r8,%rdx,8), %xmm0, %xmm4
	vmovsd	(%rax,%rdx,8), %xmm2
	vsubsd	%xmm4, %xmm2, %xmm2
	vmovsd	%xmm2, (%rax,%rdx,8)
	addq	$1, %rdx
	cmpq	%rdx, %rsi
	jne	.L35
	movq	%rax, %rdx
	vxorpd	%xmm2, %xmm2, %xmm2
	movq	-24(%rsp), %rdi
	.p2align 5
.L36:
	vmovsd	(%rdx), %xmm0
	vmulsd	%xmm0, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm2, %xmm2
	addq	$8, %rdx
	cmpq	%rdx, %rdi
	jne	.L36
	vdivsd	%xmm3, %xmm2, %xmm3
	movl	$0, %edx
	.p2align 5
.L37:
	vmulsd	(%rcx,%rdx,8), %xmm3, %xmm0
	vaddsd	(%rax,%rdx,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%rdx,8)
	addq	$1, %rdx
	cmpq	%rdx, %rsi
	jne	.L37
.L33:
	addq	$1, -40(%rsp)
	movq	-40(%rsp), %rdi
	movq	-32(%rsp), %rdx
	cmpq	%rdx, %rdi
	je	.L1
	vmovapd	%xmm2, %xmm3
.L20:
	movl	$0, %edx
	movl	$0, %edi
	movq	-72(%rsp), %r11
	subq	$1, %r11
	cmpq	$0, -56(%rsp)
	jle	.L38
	movq	%rsi, -16(%rsp)
	movq	%r14, -8(%rsp)
	movq	%rax, 56(%rsp)
	jmp	.L31
.L45:
	vmovapd	%xmm3, %xmm2
.L1:
	vmovapd	%xmm2, %xmm0
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret
.L80:
	vmovsd	%xmm0, (%r8,%rax)
.L30:
	addq	$1, %rsi
	addq	%r10, %r14
	cmpq	%rsi, -72(%rsp)
	je	.L72
.L34:
	leaq	0(,%r14,8), %rax
	movl	$0, %edx
	testq	%r10, %r10
	jg	.L27
	jmp	.L30
.L25:
	cmpq	%rdx, %rbx
	jle	.L80
.L39:
	vsubsd	8(%rcx,%rax), %xmm0, %xmm0
.L26:
	vmovsd	%xmm0, (%r8,%rax)
	addq	$1, %rdx
	addq	$8, %rax
	cmpq	%rdx, %r10
	je	.L30
.L27:
	vmulsd	(%rcx,%rax), %xmm1, %xmm0
	testq	%rdi, %rdi
	jle	.L21
	vsubsd	(%r12,%rax), %xmm0, %xmm0
.L21:
	cmpq	%rdi, %r9
	jle	.L22
	vsubsd	0(%r13,%rax), %xmm0, %xmm0
.L22:
	testq	%rsi, %rsi
	jle	.L23
	vsubsd	0(%rbp,%rax), %xmm0, %xmm0
.L23:
	cmpq	%rsi, %r11
	jle	.L24
	vsubsd	(%r15,%rax), %xmm0, %xmm0
.L24:
	testq	%rdx, %rdx
	jle	.L25
	vsubsd	-8(%rcx,%rax), %xmm0, %xmm0
	cmpq	%rdx, %rbx
	jg	.L39
	jmp	.L26
.L81:
	vmovsd	%xmm0, (%r8,%rdx)
.L13:
	addq	$1, %rsi
	addq	%r10, %rdi
	cmpq	%rsi, -72(%rsp)
	je	.L11
.L17:
	leaq	0(,%rdi,8), %rdx
	movl	$0, %ecx
	testq	%r10, %r10
	jg	.L10
	jmp	.L13
.L8:
	cmpq	%rcx, %rbp
	jle	.L81
.L41:
	vsubsd	8(%rax,%rdx), %xmm0, %xmm0
.L9:
	vmovsd	%xmm0, (%r8,%rdx)
	addq	$1, %rcx
	addq	$8, %rdx
	cmpq	%rcx, %r10
	je	.L13
.L10:
	vmulsd	(%rax,%rdx), %xmm1, %xmm0
	testq	%r9, %r9
	jle	.L4
	vsubsd	0(%r13,%rdx), %xmm0, %xmm0
.L4:
	cmpq	%r9, %rbx
	jle	.L5
	vsubsd	(%r14,%rdx), %xmm0, %xmm0
.L5:
	testq	%rsi, %rsi
	jle	.L6
	vsubsd	(%r12,%rdx), %xmm0, %xmm0
.L6:
	cmpq	%rsi, %r11
	jle	.L7
	vsubsd	(%r15,%rdx), %xmm0, %xmm0
.L7:
	testq	%rcx, %rcx
	jle	.L8
	vsubsd	-8(%rax,%rdx), %xmm0, %xmm0
	cmpq	%rcx, %rbp
	jg	.L41
	jmp	.L9
	.size	cg, .-cg
	.section	.rodata.cst8,"aM",@progbits,8
	.align 8
.LC1:
	.long	0
	.long	1075314688
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
