	.text
	.globl	histogram
	.type	histogram, @function
	.p2align 4,,15

histogram:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%rcx, %r15
	subq	$8, %rsp
	andq	$-64, %rsp

	testq	%r14, %r14
	jle	.Lafter_zero

	vpxor	%ymm0, %ymm0, %ymm0
	xorq	%rax, %rax
	movq	%r14, %rbx
	andq	$-4, %rbx
	jz	.Lz_tail

.Lz_vec:
	vmovdqa	%ymm0, (%r15,%rax,8)
	addq	$4, %rax
	cmpq	%rbx, %rax
	jb	.Lz_vec

.Lz_tail:
	cmpq	%r14, %rax
	jae	.Lafter_zero
.Lz_sca:
	movq	$0, (%r15,%rax,8)
	incq	%rax
	cmpq	%r14, %rax
	jb	.Lz_sca

.Lafter_zero:
	testq	%r12, %r12
	jle	.Lrestore

	cmpq	$2048, %r14
	jg	.Ldirect

	subq	$16384, %rsp
	movq	%rsp, %rbx

	vpxor	%ymm0, %ymm0, %ymm0
	xorq	%rax, %rax
.Llzero:
	vmovdqa	%ymm0,      (%rbx,%rax,8)
	vmovdqa	%ymm0,   32(%rbx,%rax,8)
	vmovdqa	%ymm0,   64(%rbx,%rax,8)
	vmovdqa	%ymm0,   96(%rbx,%rax,8)
	addq	$16, %rax
	cmpq	$2048, %rax
	jb	.Llzero

	xorq	%rax, %rax
.Llfill:
	movq	(%r13,%rax,8), %rcx
	incq	(%rbx,%rcx,8)
	incq	%rax
	cmpq	%r12, %rax
	jb	.Llfill

	xorq	%rax, %rax
.Llmerg:
	movq	(%rbx,%rax,8), %rcx
	addq	%rcx, (%r15,%rax,8)
	incq	%rax
	cmpq	%r14, %rax
	jb	.Llmerg

	leaq	-48(%rbp), %rsp
	jmp	.Lrestore

.Ldirect:
	xorq	%rax, %rax
.Ldir:
	movq	(%r13,%rax,8), %rcx
	incq	(%r15,%rcx,8)
	incq	%rax
	cmpq	%r12, %rax
	jb	.Ldir

.Lrestore:
	leaq	-48(%rbp), %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	histogram, .-histogram
