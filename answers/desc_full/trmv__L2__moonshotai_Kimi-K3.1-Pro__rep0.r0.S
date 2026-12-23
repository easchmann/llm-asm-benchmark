	.text
	.globl	trmv
	.type	trmv, @function

/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * rdi = n, rsi = L, rdx = x, rcx = y
 *
 * Each row is processed as a dot product of length i + 1, so no
 * element above the diagonal is ever accessed.
 */
trmv:
	leaq	(,%rdi,8), %r10		/* row stride in bytes */
	movq	%rsi, %r9		/* pointer to current row of L */
	xorl	%r8d, %r8d		/* i = 0 */

	.p2align 4
.Lrow_loop:
	leaq	1(%r8), %r11		/* number of valid entries in row */
	movq	%r11, %rsi
	andq	$-4, %rsi		/* vectorized length, rounded down */

	vxorpd	%ymm0, %ymm0, %ymm0	/* four partial sums */
	xorl	%eax, %eax		/* j = 0 */

	.p2align 4
.Lvector_loop:
	cmpq	%rsi, %rax
	jae	.Lreduce

	vmovupd	(%r9,%rax,8), %ymm1
	vmulpd	(%rdx,%rax,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rax
	jmp	.Lvector_loop

.Lreduce:
	/* Reduce the four double-precision partial sums to one scalar. */
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	/* Handle the remaining zero to three elements. */
	.p2align 4
.Lscalar_loop:
	cmpq	%r11, %rax
	jae	.Lstore

	vmovsd	(%r9,%rax,8), %xmm1
	vmulsd	(%rdx,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	jmp	.Lscalar_loop

.Lstore:
	vmovsd	%xmm0, (%rcx,%r8,8)
	incq	%r8
	addq	%r10, %r9
	cmpq	%rdi, %r8
	jb	.Lrow_loop

	vzeroupper
	ret

	.size	trmv, .-trmv
	.section	.note.GNU-stack,"",@progbits
