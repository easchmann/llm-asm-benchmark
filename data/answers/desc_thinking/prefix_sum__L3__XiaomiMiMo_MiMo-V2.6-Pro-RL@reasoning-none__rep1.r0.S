/* void prefix_sum(long n, const long *a, long *out);
 *
 * System V AMD64 ABI:
 *   rdi = n          (>= 1)
 *   rsi = a   (const long*)
 *   rdx = out (long*)
 *
 * A and out do not overlap; out[0..n-1] = cumsum(a[0..n-1]).
 */

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	/* xmm5 holds the running total broadcast to both qword slots. */
	pxor	%xmm5, %xmm5

	cmpq	$8, %rdi
	jl	.Lrest

	/* ---------- main loop: 8 elements per iteration ---------- */
.Lmain:
	/* ---- first group of 4 ---- */
	movdqu	(%rsi), %xmm0		/* xmm0 = [a0,a1,a2,a3] */
	movdqa	%xmm0, %xmm1
	pslldq	$8, %xmm1		/* [0, a0, a1, a2] */
	paddq	%xmm1, %xmm0		/* [a0, a0+a1, a1+a2, a2+a3] */
	pslldq	$8, %xmm1		/* [0, 0, a0, a1] */
	paddq	%xmm1, %xmm0		/* [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3] */
	paddq	%xmm5, %xmm0		/* add carried total */
	movdqu	%xmm0, (%rdx)

	/* ---- second group of 4 ---- */
	movdqu	32(%rsi), %xmm2
	movdqa	%xmm2, %xmm3
	pslldq	$8, %xmm3
	paddq	%xmm3, %xmm2
	pslldq	$8, %xmm3
	paddq	%xmm3, %xmm2		/* local prefix of second group */
	/* carry total after first group = xmm0[3] */
	movhlps	%xmm0, %xmm3		/* xmm3[0] = xmm0[127:64]  (= element 3) */
	punpcklqdq %xmm3, %xmm3		/* broadcast to both qwords */
	paddq	%xmm3, %xmm2
	movdqu	%xmm2, 32(%rdx)

	/* new carry total = last element of xmm2 (= element 3) */
	movhlps	%xmm2, %xmm3
	punpcklqdq %xmm3, %xmm3
	movdqa	%xmm3, %xmm5

	subq	$8, %rdi
	addq	$64, %rsi
	addq	$64, %rdx
	cmpq	$8, %rdi
	jge	.Lmain

	/* ---------- tail: 1 .. 7 remaining elements ---------- */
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
	ret
	.size	prefix_sum, .-prefix_sum
