/* histogram(long n, const long *data, long nbins, long *hist)
 * SysV x86-64: rdi = n, rsi = data, rdx = nbins, rcx = hist
 * Leaf function: no callee-saved registers are touched, no stack frame.
 */
	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	/* ---- Phase 1: zero hist[0 .. nbins-1] ---- */

	/* ymm0/xmm0 = 0 (VEX vpxor on xmm also zeroes the upper 128 bits) */
	vpxor	%xmm0, %xmm0, %xmm0

	/* r8 = hist_end = hist + 8*nbins */
	lea	(%rcx,%rdx,8), %r8

	/* cursor r9 = hist */
	mov	%rcx, %r9

	/* main loop: 32-byte zero stores while 32 bytes remain in bounds */
.L_zvec_loop:
	lea	32(%r9), %r10
	cmp	%r8, %r10
	ja	.L_ztail
	vmovdqu	%ymm0, (%r9)
	add	$32, %r9
	jmp	.L_zvec_loop

	/* tail: up to three zeroed qword stores, one per 8 remaining bytes */
.L_ztail:
	cmp	%r8, %r9
	jae	.L_zdone
	movq	%xmm0, (%r9)
	add	$8, %r9
	jmp	.L_ztail

.L_zdone:
	/* ---- Phase 2: count loop ---- */

	/* r8 = data_end = data + 8*n */
	lea	(%rsi,%rdi,8), %r8

	/* unrolled-by-4 main body: requires 32 more bytes of data */
.L_cnt_loop:
	lea	32(%rsi), %r10
	cmp	%r8, %r10
	ja	.L_cnt_tail

	mov	(%rsi), %rax
	incq	(%rcx,%rax,8)
	mov	8(%rsi), %rax
	incq	(%rcx,%rax,8)
	mov	16(%rsi), %rax
	incq	(%rcx,%rax,8)
	mov	24(%rsi), %rax
	incq	(%rcx,%rax,8)

	add	$32, %rsi
	jmp	.L_cnt_loop

	/* tail: one element at a time, up to three iterations */
.L_cnt_tail:
	cmp	%r8, %rsi
	jae	.L_done
	mov	(%rsi), %rax
	incq	(%rcx,%rax,8)
	add	$8, %rsi
	jmp	.L_cnt_tail

.L_done:
	vzeroupper
	ret
	.size	histogram, .-histogram
