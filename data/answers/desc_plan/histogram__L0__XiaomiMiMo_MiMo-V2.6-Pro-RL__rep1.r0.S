/*
 * histogram -- x86-64 (System V AMD64 ABI), GNU as, AT&T syntax
 *
 *   void histogram(long n, const long *data, long nbins, long *hist)
 *
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Phase A zeroes hist[0 .. nbins-1] with AVX2 32-byte stores plus a
 * small SSE2 / scalar tail; Phase B accumulates hist[data[i]]++ with a
 * scalar read-modify-write loop (no AVX scatter exists before AVX-512).
 *
 * No callee-saved registers are used, no stack frame is created and no
 * function is called, so rsp is never touched.
 */

	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	/* ---- save arguments into scratch/permanent registers ---------- */
	movq	%rdi, %r8		/* r8  = n        (kept) */
	movq	%rsi, %r9		/* r9  = data     (kept) */
	movq	%rdx, %r10		/* r10 = nbins    (kept for Phase A) */
	movq	%rcx, %r11		/* r11 = hist     (kept for Phase B) */

	/* ================== Phase A: zero hist ======================== */
	vpxor	%ymm0, %ymm0, %ymm0	/* ymm0 = 32 zero bytes */

	movq	%r11, %rdi		/* rdi = current write address */
	movq	%r10, %rdx
	shrq	$2, %rdx		/* rdx = floor(nbins/4) */
	testq	%rdx, %rdx
	jz	.Lbins_tail		/* skip when nbins < 4 */
	.p2align 4
.Lbins_loop:
	vmovdqu	%ymm0, (%rdi)		/* zero 4 bins = 32 bytes */
	addq	$32, %rdi
	decq	%rdx
	jnz	.Lbins_loop

.Lbins_tail:
	movq	%r10, %rcx
	andq	$3, %rcx		/* rcx = nbins mod 4  (0..3) */
	jz	.LphaseB		/* nothing left to write */
	cmpq	$2, %rcx
	jb	.Lbins_one		/* exactly 1 bin left */
	vmovdqu	%xmm0, (%rdi)		/* zero 2 bins = 16 bytes */
	addq	$16, %rdi
	subq	$2, %rcx
	jz	.LphaseB		/* 2 bins were the whole tail */
.Lbins_one:
	xorl	%eax, %eax
	movq	%rax, (%rdi)		/* zero the last bin (8 bytes) */

	/* ================== Phase B: hist[data[i]]++ ================== */
.LphaseB:
	movq	%r9, %rdi		/* rdi = walking pointer over data */
	movq	%r8, %rdx
	shrq	$2, %rdx		/* rdx = floor(n/4) */
	testq	%rdx, %rdx
	jz	.Ldata_main_done	/* n < 4: only the tail runs */
	.p2align 4
.Ldata_main:
	movq	(%rdi), %rax
	incq	(%r11, %rax, 8)		/* hist[data[i+0]]++ */
	movq	8(%rdi), %rax
	incq	(%r11, %rax, 8)		/* hist[data[i+1]]++ */
	movq	16(%rdi), %rax
	incq	(%r11, %rax, 8)		/* hist[data[i+2]]++ */
	movq	24(%rdi), %rax
	incq	(%r11, %rax, 8)		/* hist[data[i+3]]++ */
	addq	$32, %rdi		/* 4 elements * 8 bytes */
	decq	%rdx
	jnz	.Ldata_main

.Ldata_main_done:
	movq	%r8, %rcx
	andq	$3, %rcx		/* rcx = n mod 4  (0..3) */
	jz	.Ldone
	.p2align 4
.Ldata_tail:
	movq	(%rdi), %rax
	incq	(%r11, %rax, 8)
	addq	$8, %rdi
	decq	%rcx
	jnz	.Ldata_tail

.Ldone:
	vzeroupper			/* clean upper ymm halves for caller */
	ret

	.size	histogram, .-histogram

	.section .note.GNU-stack,"",@progbits
