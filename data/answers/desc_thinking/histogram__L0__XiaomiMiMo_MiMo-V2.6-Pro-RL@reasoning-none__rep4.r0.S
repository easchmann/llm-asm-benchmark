	.text
	.globl	histogram
	.type	histogram, @function
	.p2align 4,,15

histogram:
	#   n     = %rdi
	#   data  = %rsi
	#   nbins = %rdx
	#   hist  = %rcx

	pushq	%rbp
	movq	%rsp, %rbp          # base frame
	pushq	%rbx

	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12          # n
	movq	%rsi, %r13          # data
	movq	%rdx, %r14          # nbins
	movq	%rcx, %r15          # hist

	# ---- zero init hist ----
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

	# ---- choose strategy ----
	cmpq	$2048, %r14
	jg	.Ldirect

	# ---- local buffer on stack (16 KiB + slack for alignment) ----
	subq	$16416, %rsp          # keep 16-byte alignment
	movq	%rsp, %rbx
	andq	$-64, %rbx            # 64-byte align for vmovdqa

	# zero local buffer (2048 entries)
	vpxor	%ymm0, %ymm0, %ymm0
	xorq	%rax, %rax
.Llzero:
	vmovdqa	%ymm0,      (%rbx,%rax,8)
	vmovdqa	%ymm0,    32(%rbx,%rax,8)
	vmovdqa	%ymm0,    64(%rbx,%rax,8)
	vmovdqa	%ymm0,    96(%rbx,%rax,8)
	addq	$16, %rax
	cmpq	$2048, %rax
	jb	.Llzero

	# fill local buffer
	xorq	%rax, %rax
.Llfill:
	movq	(%r13,%rax,8), %rcx
	incq	(%rbx,%rcx,8)
	incq	%rax
	cmpq	%r12, %rax
	jb	.Llfill

	# merge local buffer into hist (hist already zero)
	xorq	%rax, %rax
.Llmerg:
	movq	(%rbx,%rax,8), %rcx
	addq	%rcx, (%r15,%rax,8)
	incq	%rax
	cmpq	%r14, %rax
	jb	.Llmerg

	jmp	.Lrestore

	# ---- direct path ----
.Ldirect:
	xorq	%rax, %rax
.Ldir:
	movq	(%r13,%rax,8), %rcx
	incq	(%r15,%rcx,8)
	incq	%rax
	cmpq	%r12, %rax
	jb	.Ldir

.Lrestore:
	# restore stack to frame base and pop saved registers
	leaq	-32(%rbp), %rsp     # skip rbp + rbp-saved registers region
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	histogram, .-histogram
