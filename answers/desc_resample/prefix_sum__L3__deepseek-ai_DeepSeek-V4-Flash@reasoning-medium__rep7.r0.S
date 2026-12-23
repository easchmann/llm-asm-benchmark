/* prefix_sum: compute prefix sums of a long array */
	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	/* rdi = n, rsi = a, rdx = out */
	movq	%rdi, %r8           /* r8 = n */
	andq	$-4, %r8            /* r8 = n & ~3 (block count) */
	xorl	%ecx, %ecx          /* i = 0 */
	xorl	%r10d, %r10d        /* total = 0 */

	vpxor	%ymmZero, %ymmZero, %ymmZero   /* zero vector */

	/* Main AVX2 loop: process 4 long elements per iteration */
.Lloop:
	cmpq	%r8, %rcx
	jge	.Lremainder

	vmovdqu	(%rsi,%rcx,8), %ymm0       /* load a[i..i+3] */
	/* shift right by 1: [0, a[i], a[i+1], a[i+2]] */
	vpermq	$0x93, %ymm0, %ymm1        /* [a[i+3], a[i], a[i+1], a[i+2]] */
	vpblendd $0xFC, %ymm1, %ymmZero, %ymm2 /* zero low qword */
	vpaddq	%ymm0, %ymm2, %ymm1        /* pair-sums: [a[i], a[i]+a[i+1], a[i+1]+a[i+2], a[i+2]+a[i+3]] */

	/* shift right by 2: [0, 0, a[i], a[i]+a[i+1]] */
	vpermq	$0x93, %ymm1, %ymm3        /* [last, first, second, third] */
	vpblendd $0xF0, %ymm3, %ymmZero, %ymm4 /* zero low two qwords */
	vpaddq	%ymm1, %ymm4, %ymm5        /* prefix sums within block */

	/* add running total to all elements */
	vpbroadcastq %r10, %ymm6
	vpaddq	%ymm5, %ymm6, %ymm5

	vmovdqu	%ymm5, (%rdx,%rcx,8)       /* store out[i..i+3] */

	/* update total with sum of this block (last element) */
	vextracti128 $1, %ymm5, %xmm7       /* xmm7 = high two 64-bit values */
	vpextrq	$1, %xmm7, %r11             /* r11 = block total */
	addq	%r11, %r10

	addq	$4, %rcx
	jmp	.Lloop

	/* Handle remaining 0-3 elements with a scalar loop */
.Lremainder:
	cmpq	%rdi, %rcx
	jge	.Ldone
.Lscalar:
	movq	(%rsi,%rcx,8), %r11
	addq	%r11, %r10
	movq	%r10, (%rdx,%rcx,8)
	incq	%rcx
	cmpq	%rdi, %rcx
	jl	.Lscalar
.Ldone:
	ret
	.size	prefix_sum, .-prefix_sum
