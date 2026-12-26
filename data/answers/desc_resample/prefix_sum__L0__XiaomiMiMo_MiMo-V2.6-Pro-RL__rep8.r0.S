/* prefix_sum(long n, const long *a, long *out)
 * x86-64 System V: rdi = n, rsi = a, rdx = out
 * out[i] = a[0] + ... + a[i]   (64-bit signed, two's complement wrap)
 */
	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
	.p2align 4
prefix_sum:
	/* running carry vector: [c, c, c, c] with c = sum of elements before the block */
	vpxor	%ymm3, %ymm3, %ymm3
	xorl	%eax, %eax			/* i = 0 */

	movq	%rdi, %rcx
	andq	$-8, %rcx			/* vector-limit: 8-element steps */
	cmpq	%rcx, %rax
	jae	.Lafter8

	.p2align 4
.Lloop8:
	vmovdqu	0(%rsi,%rax,8), %ymm0		/* A = a[i .. i+3]   */
	vmovdqu	32(%rsi,%rax,8), %ymm2		/* B = a[i+4 .. i+7] */

	vpslldq	$8, %ymm0, %ymm1
	vpslldq	$8, %ymm2, %ymm4
	vpaddq	%ymm1, %ymm0, %ymm0		/* [a0, a0+a1, a2, a2+a3] */
	vpaddq	%ymm4, %ymm2, %ymm2		/* [b0, b0+b1, b2, b2+b3] */

	vpshufd	$0xEE, %xmm0, %xmm1		/* ymm1 = [s1, s1, 0, 0] */
	vpshufd	$0xEE, %xmm2, %xmm5
	vpermq	$0x4E, %ymm1, %ymm1		/* [0, 0, s1, s1] */
	vpermq	$0x4E, %ymm5, %ymm5
	vpaddq	%ymm1, %ymm0, %ymm0		/* local inclusive prefix */
	vpaddq	%ymm5, %ymm2, %ymm2

	vpaddq	%ymm3, %ymm0, %ymm0		/* + carry-in */
	vmovdqu	%ymm0, 0(%rdx,%rax,8)
	vpermq	$0xFF, %ymm0, %ymm3		/* carry = sum through end of A */

	vpaddq	%ymm3, %ymm2, %ymm2		/* + carry-in */
	vmovdqu	%ymm2, 32(%rdx,%rax,8)
	vpermq	$0xFF, %ymm2, %ymm3		/* carry = sum through end of B */

	addq	$8, %rax
	cmpq	%rcx, %rax
	jb	.Lloop8

.Lafter8:
	testb	$4, %dil			/* n % 8 >= 4 ? */
	jz	.Ltail

	vmovdqu	0(%rsi,%rax,8), %ymm0
	vpslldq	$8, %ymm0, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0
	vpshufd	$0xEE, %xmm0, %xmm1
	vpermq	$0x4E, %ymm1, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0
	vpaddq	%ymm3, %ymm0, %ymm0
	vmovdqu	%ymm0, 0(%rdx,%rax,8)
	vpermq	$0xFF, %ymm0, %ymm3
	addq	$4, %rax

.Ltail:
	vmovq	%xmm3, %r8			/* running sum (all lanes equal) */
	.p2align 4
.Ltail_loop:
	cmpq	%rdi, %rax
	jae	.Ldone
	movq	0(%rsi,%rax,8), %rcx
	addq	%rcx, %r8
	movq	%r8, 0(%rdx,%rax,8)
	addq	$1, %rax
	jmp	.Ltail_loop

.Ldone:
	vzeroupper
	ret
	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits
