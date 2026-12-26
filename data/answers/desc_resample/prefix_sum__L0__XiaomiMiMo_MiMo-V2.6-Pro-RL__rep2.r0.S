/*  void prefix_sum(long n, const long *a, long *out);
 *
 *  Inclusive prefix sum: out[i] = a[0] + ... + a[i],  i = 0 .. n-1
 *  SysV AMD64:  n in %rdi,  a in %rsi,  out in %rdx     (n >= 1)
 *  Requires AVX2, uses no other function, does not touch callee-saved regs.
 */
	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
	.p2align	4
prefix_sum:
	xorl	%eax, %eax		/* s = 0 */
	cmpq	$4, %rdi
	jb	.Lscalar		/* fewer than 4 elements: scalar only */

	vpxor	%ymm3, %ymm3, %ymm3	/* ymm3 = broadcast(s = 0) */

	.p2align	4
.Lvec:
	vmovdqu		(%rsi), %ymm0		/* x = a[i .. i+3] = [x0 x1 x2 x3] */

	/* --- inclusive prefix sum of the 4 values inside the register --- */
	vperm2i128	$8, %ymm0, %ymm0, %ymm1	/* [  0    0   x0   x1] */
	vpalignr	$8, %ymm1, %ymm0, %ymm2	/* [  0   x0   x1   x2] */
	vpaddq		%ymm2, %ymm0, %ymm0	/* [ x0, x0+x1, x1+x2, x2+x3] */
	vperm2i128	$8, %ymm0, %ymm0, %ymm1	/* [  0,  0,  y0,  y1]   */
	vpaddq		%ymm1, %ymm0, %ymm0	/* [p0, p1, p2, p3]  (prefix sums) */

	/* --- add the running sum carried from earlier blocks --- */
	vpaddq		%ymm3, %ymm0, %ymm0
	vmovdqu		%ymm0, (%rdx)		/* out[i .. i+3] */
	vpermq		$0xFF, %ymm0, %ymm3	/* s = broadcast(out[i+3]) */

	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rdi
	cmpq	$4, %rdi
	jae	.Lvec

	vmovq	%xmm3, %rax		/* s = running sum for the tail */

.Lscalar:				/* 0 < rdi < 4 elements left (or 0) */
	testq	%rdi, %rdi
	jz	.Ldone
.Lscal:
	addq	(%rsi), %rax		/* s += a[i] */
	movq	%rax, (%rdx)		/* out[i] = s */
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lscal
.Ldone:
	vzeroupper
	ret
	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits
