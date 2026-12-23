	.text
	.globl	histogram
	.type	histogram, @function

/* void histogram(long n, const long *data, long nbins, long *hist)
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 */
histogram:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13

	movq	%rdx, %rbx		/* rbx = nbins (kept for the whole body) */

/* ---------------- zero hist[0..nbins-1] ---------------- */
	vpxor	%xmm0, %xmm0, %xmm0
	movq	%rcx, %rax
	movq	%rbx, %r11
	shrq	$2, %r11		/* number of 4-element blocks */
	jz	.Lz0t
.Lz0:
	vmovdqu	%ymm0, (%rax)
	addq	$32, %rax
	decq	%r11
	jnz	.Lz0
.Lz0t:
	movq	%rbx, %r11
	andq	$3, %r11
	jz	.Lz0d
.Lz0s:
	movq	$0, (%rax)
	addq	$8, %rax
	decq	%r11
	jnz	.Lz0s
.Lz0d:

/* Choose strategy: for small nbins and enough data, use 4 private
 * histograms (1 in the caller's array + 3 on the stack) to break the
 * store-to-load-forwarding dependency chain on repeated bins. */
	cmpq	$256, %rbx
	ja	.Lsimple
	cmpq	$64, %rdi
	jb	.Lsimple

/* ---------------- 4-way private histogram path ---------------- */
	leaq	31(,%rbx,8), %r12
	andq	$-32, %r12		/* bytes per private copy (mult. of 32) */
	leaq	(%r12,%r12,2), %r13	/* 3 copies */
	subq	%r13, %rsp
	andq	$-32, %rsp		/* 32-byte aligned scratch */

	movq	%rsp, %rax
	movq	%r13, %r11
.Lz1:
	vmovdqa	%ymm0, (%rax)		/* ymm0 is still zero */
	addq	$32, %rax
	subq	$32, %r11
	jnz	.Lz1

	movq	%rsp, %r8		/* h1 */
	leaq	(%rsp,%r12), %r9	/* h2 */
	leaq	(%rsp,%r12,2), %r10	/* h3 */
					/* h0 = rcx (the output array) */

	movq	%rdi, %r11
	andq	$-4, %r11
	leaq	(%rsi,%r11,8), %r11	/* end of 4-element main loop */
.Lm:
	movq	(%rsi), %rax
	movq	8(%rsi), %rdx
	movq	16(%rsi), %r12
	movq	24(%rsi), %r13
	incq	(%rcx,%rax,8)
	incq	(%r8,%rdx,8)
	incq	(%r9,%r12,8)
	incq	(%r10,%r13,8)
	addq	$32, %rsi
	cmpq	%r11, %rsi
	jb	.Lm

	andq	$3, %rdi
	jz	.Lmerge
.Lmt1:
	movq	(%rsi), %rax
	incq	(%rcx,%rax,8)
	addq	$8, %rsi
	decq	%rdi
	jnz	.Lmt1

/* hist[b] += h1[b] + h2[b] + h3[b] */
.Lmerge:
	xorl	%eax, %eax		/* byte offset */
	movq	%rbx, %r12
	shrq	$2, %r12
	jz	.Lmg2
.Lmg1:
	vmovdqu	(%rcx,%rax), %ymm0
	vpaddq	(%r8,%rax), %ymm0, %ymm0
	vmovdqu	(%r9,%rax), %ymm1
	vpaddq	(%r10,%rax), %ymm1, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0
	vmovdqu	%ymm0, (%rcx,%rax)
	addq	$32, %rax
	decq	%r12
	jnz	.Lmg1
.Lmg2:
	movq	%rbx, %r12
	andq	$3, %r12
	jz	.Ldone
.Lmg3:
	movq	(%r8,%rax), %rdx
	addq	(%r9,%rax), %rdx
	addq	(%r10,%rax), %rdx
	addq	%rdx, (%rcx,%rax)
	addq	$8, %rax
	decq	%r12
	jnz	.Lmg3
	jmp	.Ldone

/* ---------------- plain single-histogram path ---------------- */
.Lsimple:
	cmpq	$4, %rdi
	jb	.Ls2
	movq	%rdi, %r11
	andq	$-4, %r11
	leaq	(%rsi,%r11,8), %r11
.Ls1:
	movq	(%rsi), %rax
	movq	8(%rsi), %rdx
	movq	16(%rsi), %r8
	movq	24(%rsi), %r9
	incq	(%rcx,%rax,8)
	incq	(%rcx,%rdx,8)
	incq	(%rcx,%r8,8)
	incq	(%rcx,%r9,8)
	addq	$32, %rsi
	cmpq	%r11, %rsi
	jb	.Ls1
	andq	$3, %rdi
.Ls2:
	testq	%rdi, %rdi
	jz	.Ldone
.Ls3:
	movq	(%rsi), %rax
	incq	(%rcx,%rax,8)
	addq	$8, %rsi
	decq	%rdi
	jnz	.Ls3

.Ldone:
	vzeroupper
	leaq	-24(%rbp), %rsp
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	histogram, .-histogram
	.section	.note.GNU-stack,"",@progbits
