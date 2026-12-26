/* void prefix_sum(long n, const long *a, long *out);
 *
 * System V AMD64 ABI:
 *   rdi = n          (>= 1)
 *   rsi = a   (const long*)
 *   rdx = out (long*)
 *
 * Computes out[i] = sum(a[0..i]) for i in 0..n-1.  a and out do not overlap.
 */

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	pushq	%rbp
	movq	%rsp, %rbp

	testq	%rdi, %rdi
	jle	.Ldone

	/* xmm5 = running total broadcast to both qword lanes. */
	pxor	%xmm5, %xmm5

	cmpq	$8, %rdi
	jl	.Lrest

	/* ------------------------------------------------------------
	 * Main loop: 8 elements per iteration.
	 *  v0 = a[i..i+3], v1 = a[i+4..i+7]
	 *  s = v0+v1                        (3-free reduction of both)
	 *  prefix of v0 = v0 + (v0 << 8) + (v0 << 16) + (v0 << 24) ...
	 *  prefix of v1 = v1 + (v1 << 8) + (v1 << 16) + (v1 << 24) ...
	 *   (mskb fixups the low lane when needed)
	 *  out[i..i+7] = concat(prefix(v0), prefix(v1)+carry)
	 * ------------------------------------------------------------
	 */
.Lmain:
	/* ---- first 4 elements ---- */
	movdqu	(%rsi), %xmm0		/* [a0 a1 a2 a3] */

	movdqa	%xmm0, %xmm1
	psllq	$8, %xmm1		/* [   a0<<8   a1<<8   a2<<8   a3<<8] */
	paddq	%xmm1, %xmm0		/* [a0,      a0+a1,  a1+a2,  a2+a3]  */
	movdqa	%xmm0, %xmm1
	psllq	$16, %xmm1
	paddq	%xmm1, %xmm0		/* [a0,      a0+a1,  a0+a1+a2, ...]  */
	movdqa	%xmm0, %xmm1
	psllq	$32, %xmm1
	paddq	%xmm1, %xmm0		/* full prefix of 4 (lane0 already ok)*/
	movdqa	%xmm0, %xmm1
	psllq	$64, %xmm1		/* 0 */
	paddq	%xmm1, %xmm0

	/* ---- second 4 elements ---- */
	movdqu	32(%rsi), %xmm2		/* [b0 b1 b2 b3] */

	movdqa	%xmm2, %xmm3
	psllq	$8, %xmm3
	paddq	%xmm3, %xmm2
	movdqa	%xmm2, %xmm3
	psllq	$16, %xmm3
	paddq	%xmm3, %xmm2
	movdqa	%xmm2, %xmm3
	psllq	$32, %xmm3
	paddq	%xmm3, %xmm2		/* full prefix of second group */
	movdqa	%xmm2, %xmm3
	psllq	$64, %xmm3
	paddq	%xmm3, %xmm2

	/* combine with carry (xmm5 holds broadcast of total so far) */
	paddq	%xmm5, %xmm0
	paddq	%xmm5, %xmm2

	movdqu	%xmm0, (%rdx)
	movdqu	%xmm2, 32(%rdx)

	/* new carry = out[i+7] = rdx[7] == out[32+24] */
	movdqu	32(%rdx), %xmm3
	pextrq	$1, %xmm3, %rax
	movq	%rax, %xmm5
	movlhps	%xmm5, %xmm5		/* broadcast */

	subq	$8, %rdi
	addq	$64, %rsi
	addq	$64, %rdx
	cmpq	$8, %rdi
	jge	.Lmain

.Lrest:
	testq	%rdi, %rdi
	jle	.Ldone

	movq	%xmm5, %rax		/* extract running total */
.Lrest_loop:
	addq	(%rsi), %rax
	movq	%rax, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lrest_loop

.Ldone:
	popq	%rbp
	ret
	.size	prefix_sum, .-prefix_sum
