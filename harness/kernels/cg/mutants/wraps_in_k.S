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
	movq	%rdi, %r13
	movq	%rdi, -48(%rsp)
	movq	%rsi, %r12
	movq	%rsi, -64(%rsp)
	movq	%rcx, -24(%rsp)
	movq	%r8, %rbx
	movq	%r9, %rax
	movq	56(%rsp), %rcx
	movq	%rdi, %r10
	imulq	%rsi, %r10
	imulq	%rdx, %r10
	leaq	0(,%r10,8), %rdi
	leaq	(%rcx,%rdi), %rsi
	leaq	(%rsi,%rdi), %r11
	testq	%r13, %r13
	jle	.L2
	movq	%r12, %r14
	imulq	%rdx, %r14
	movq	%r14, -40(%rsp)
	leaq	1(%rdx), %r15
	movq	%r15, -56(%rsp)
	movq	%r14, %r8
	negq	%r8
	leaq	(%r9,%r8,8), %r15
	leaq	(%r9,%r14,8), %rbp
	movq	%rdx, %r8
	negq	%r8
	leaq	(%r9,%r8,8), %r14
	leaq	(%r9,%rdx,8), %r8
	movl	$0, %r9d
	vmovsd	.LC1(%rip), %xmm1
	subq	$1, %r13
	subq	$1, %r12
	movq	%rdi, -32(%rsp)
	movq	%rsi, -16(%rsp)
	movq	%rbx, -8(%rsp)
	movq	%r8, %rbx
	movq	%rdx, %rcx
	jmp	.L3
.L9:
	vmovsd	%xmm0, -8(%r11,%rdx,8)
	addq	$1, %rdx
	cmpq	%r8, %rdx
	je	.L58
.L10:
	vmulsd	-8(%rax,%rdx,8), %xmm1, %xmm0
	testq	%r9, %r9
	jle	.L4
	vsubsd	-8(%r15,%rdx,8), %xmm0, %xmm0
.L4:
	cmpq	%r9, %r13
	jle	.L5
	vsubsd	-8(%rbp,%rdx,8), %xmm0, %xmm0
.L5:
	testq	%rsi, %rsi
	jle	.L6
	vsubsd	-8(%r14,%rdx,8), %xmm0, %xmm0
.L6:
	cmpq	%rsi, %r12
	jle	.L7
	vsubsd	-8(%rbx,%rdx,8), %xmm0, %xmm0
.L7:
	movq	%rdx, %rcx
	subq	%rdi, %rcx
	subq	$1, %rcx
	testq	%rcx, %rcx
	jle	.L8
	vsubsd	-16(%rax,%rdx,8), %xmm0, %xmm0
.L8:
	cmpq	%rdx, %r10
	jle	.L9
	vsubsd	(%rax,%rdx,8), %xmm0, %xmm0
	jmp	.L9
.L58:
	movq	-72(%rsp), %rcx
.L13:
	addq	$1, %rsi
	addq	%rcx, %r8
	addq	%rcx, %rdi
	cmpq	%rsi, -64(%rsp)
	je	.L11
.L14:
	leaq	1(%rdi), %rdx
	testq	%rcx, %rcx
	jle	.L13
	movq	%rcx, -72(%rsp)
	jmp	.L10
.L11:
	addq	$1, %r9
	movq	-40(%rsp), %rsi
	addq	%rsi, -56(%rsp)
	cmpq	%r9, -48(%rsp)
	je	.L53
.L3:
	cmpq	$0, -64(%rsp)
	jle	.L11
	movq	-56(%rsp), %r8
	movq	%r8, %rdi
	subq	%rcx, %rdi
	subq	$1, %rdi
	movl	$0, %esi
	jmp	.L14
.L53:
	movq	-32(%rsp), %rdi
	movq	-16(%rsp), %rsi
	movq	%rcx, %rdx
	movq	-8(%rsp), %rbx
	movq	56(%rsp), %rcx
.L2:
	testq	%r10, %r10
	jle	.L38
	movl	$0, %r8d
.L16:
	vmovsd	(%rbx,%r8,8), %xmm0
	vsubsd	(%r11,%r8,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%r8,8)
	vmovsd	%xmm0, (%rsi,%r8,8)
	addq	$1, %r8
	cmpq	%r8, %r10
	jne	.L16
	movq	%rcx, %r8
	leaq	(%rdi,%rcx), %r9
	vxorpd	%xmm3, %xmm3, %xmm3
.L17:
	vmovsd	(%r8), %xmm0
	vmulsd	%xmm0, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm3, %xmm3
	addq	$8, %r8
	cmpq	%r9, %r8
	jne	.L17
.L15:
	cmpq	$0, -24(%rsp)
	jle	.L39
	movq	-64(%rsp), %rbx
	movq	%rbx, %r15
	imulq	%rdx, %r15
	movq	%r15, -40(%rsp)
	movq	%r15, %r8
	negq	%r8
	leaq	(%rsi,%r8,8), %r13
	leaq	(%rsi,%r15,8), %r14
	movq	%rdx, %r8
	negq	%r8
	leaq	(%rsi,%r8,8), %r12
	leaq	(%rsi,%rdx,8), %r15
	leaq	(%rdi,%rcx), %r8
	movl	$0, %r9d
	vmovsd	.LC1(%rip), %xmm1
	movq	-48(%rsp), %rdi
	leaq	-1(%rdi), %rbp
	subq	$1, %rbx
	movq	%r9, -32(%rsp)
	movq	%r8, %r9
	movq	%rax, %r8
	movq	%rcx, %rax
	jmp	.L19
.L38:
	vxorpd	%xmm3, %xmm3, %xmm3
	jmp	.L15
.L25:
	vmovsd	%xmm0, -8(%r11,%rax,8)
	addq	$1, %rax
	cmpq	%r9, %rax
	je	.L59
.L26:
	vmulsd	-8(%rsi,%rax,8), %xmm1, %xmm0
	testq	%rdi, %rdi
	jle	.L20
	vsubsd	-8(%r13,%rax,8), %xmm0, %xmm0
.L20:
	cmpq	%rdi, %rbp
	jle	.L21
	vsubsd	-8(%r14,%rax,8), %xmm0, %xmm0
.L21:
	testq	%rcx, %rcx
	jle	.L22
	vsubsd	-8(%r12,%rax,8), %xmm0, %xmm0
.L22:
	cmpq	%rcx, %rbx
	jle	.L23
	vsubsd	-8(%r15,%rax,8), %xmm0, %xmm0
.L23:
	movq	%rax, %rdx
	subq	%r8, %rdx
	subq	$1, %rdx
	testq	%rdx, %rdx
	jle	.L24
	vsubsd	-16(%rsi,%rax,8), %xmm0, %xmm0
.L24:
	cmpq	%rax, %r10
	jle	.L25
	vsubsd	(%rsi,%rax,8), %xmm0, %xmm0
	jmp	.L25
.L59:
	movq	-72(%rsp), %rdx
.L29:
	addq	$1, %rcx
	addq	%rdx, %r9
	addq	%rdx, %r8
	cmpq	%rcx, -64(%rsp)
	je	.L54
.L31:
	leaq	1(%r8), %rax
	testq	%rdx, %rdx
	jle	.L29
	movq	%rdx, -72(%rsp)
	jmp	.L26
.L54:
	movq	-56(%rsp), %rax
.L27:
	addq	$1, %rdi
	movq	-40(%rsp), %rcx
	addq	%rcx, %rax
	cmpq	%rdi, -48(%rsp)
	je	.L56
.L37:
	cmpq	$0, -64(%rsp)
	jle	.L27
	movq	%rax, %r8
	subq	%rdx, %r8
	subq	$1, %r8
	movq	%rax, %r9
	movl	$0, %ecx
	movq	%rax, -56(%rsp)
	jmp	.L31
.L56:
	movq	-16(%rsp), %r9
	movq	-8(%rsp), %r8
	movq	56(%rsp), %rax
.L30:
	testq	%r10, %r10
	jle	.L40
	vxorpd	%xmm0, %xmm0, %xmm0
	movl	$0, %ecx
	.p2align 5
.L33:
	vmovsd	(%rsi,%rcx,8), %xmm2
	vmulsd	(%r11,%rcx,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	addq	$1, %rcx
	cmpq	%rcx, %r10
	jne	.L33
	vdivsd	%xmm0, %xmm3, %xmm0
	movl	$0, %ecx
	.p2align 6
.L34:
	vmulsd	(%rsi,%rcx,8), %xmm0, %xmm2
	vaddsd	(%r8,%rcx,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r8,%rcx,8)
	vmulsd	(%r11,%rcx,8), %xmm0, %xmm4
	vmovsd	(%rax,%rcx,8), %xmm2
	vsubsd	%xmm4, %xmm2, %xmm2
	vmovsd	%xmm2, (%rax,%rcx,8)
	addq	$1, %rcx
	cmpq	%rcx, %r10
	jne	.L34
	movq	%rax, %rcx
	vxorpd	%xmm2, %xmm2, %xmm2
	.p2align 5
.L35:
	vmovsd	(%rcx), %xmm0
	vmulsd	%xmm0, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm2, %xmm2
	addq	$8, %rcx
	cmpq	%r9, %rcx
	jne	.L35
	vdivsd	%xmm3, %xmm2, %xmm3
	movl	$0, %ecx
	.p2align 5
.L36:
	vmulsd	(%rsi,%rcx,8), %xmm3, %xmm0
	vaddsd	(%rax,%rcx,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%rcx,8)
	addq	$1, %rcx
	cmpq	%rcx, %r10
	jne	.L36
.L32:
	addq	$1, -32(%rsp)
	movq	-32(%rsp), %rdi
	cmpq	%rdi, -24(%rsp)
	je	.L1
	vmovapd	%xmm2, %xmm3
.L19:
	cmpq	$0, -48(%rsp)
	jle	.L30
	leaq	1(%rdx), %rcx
	movl	$0, %edi
	movq	%r9, -16(%rsp)
	movq	%r8, -8(%rsp)
	movq	%rax, 56(%rsp)
	movq	%rcx, %rax
	jmp	.L37
.L40:
	vxorpd	%xmm2, %xmm2, %xmm2
	jmp	.L32
.L39:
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
	.size	cg, .-cg
	.section	.rodata.cst8,"aM",@progbits,8
	.align 8
.LC1:
	.long	0
	.long	1075314688
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
