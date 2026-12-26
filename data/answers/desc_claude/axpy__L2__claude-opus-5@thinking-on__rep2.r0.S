/* axpy: y = a*x + y, doubles
 *
 * void axpy(long n, double a, const double *x, double *y)
 *   n   -> %rdi
 *   a   -> %xmm0
 *   x   -> %rsi
 *   y   -> %rdx
 *
 * AVX/AVX2 only (no FMA, no AVX-512). Unaligned loads/stores,
 * main loop unrolled 4x over 256-bit vectors (16 doubles/iter).
 */

	.text
	.globl	axpy
	.type	axpy, @function
	.align	16
axpy:
	testq	%rdi, %rdi
	jle	.Ldone			/* nothing to do for n <= 0 */

	vbroadcastsd %xmm0, %ymm0	/* ymm0 = {a,a,a,a} */
	xorl	%eax, %eax		/* index i = 0 */

	/* ---- main loop: 16 doubles per iteration ---- */
	movq	%rdi, %rcx
	andq	$-16, %rcx		/* rcx = n & ~15 */
	jz	.Lskip16

	.align	16
.Lloop16:
	vmovupd	(%rsi,%rax,8), %ymm1
	vmovupd	32(%rsi,%rax,8), %ymm2
	vmovupd	64(%rsi,%rax,8), %ymm3
	vmovupd	96(%rsi,%rax,8), %ymm4

	vmulpd	%ymm0, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm2, %ymm2
	vmulpd	%ymm0, %ymm3, %ymm3
	vmulpd	%ymm0, %ymm4, %ymm4

	vaddpd	(%rdx,%rax,8), %ymm1, %ymm1
	vaddpd	32(%rdx,%rax,8), %ymm2, %ymm2
	vaddpd	64(%rdx,%rax,8), %ymm3, %ymm3
	vaddpd	96(%rdx,%rax,8), %ymm4, %ymm4

	vmovupd	%ymm1, (%rdx,%rax,8)
	vmovupd	%ymm2, 32(%rdx,%rax,8)
	vmovupd	%ymm3, 64(%rdx,%rax,8)
	vmovupd	%ymm4, 96(%rdx,%rax,8)

	addq	$16, %rax
	cmpq	%rcx, %rax
	jb	.Lloop16

.Lskip16:
	/* ---- 4 doubles per iteration ---- */
	movq	%rdi, %rcx
	andq	$-4, %rcx		/* rcx = n & ~3 */
	cmpq	%rcx, %rax
	jae	.Lskip4

	.align	16
.Lloop4:
	vmovupd	(%rsi,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%rdx,%rax,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx,%rax,8)
	addq	$4, %rax
	cmpq	%rcx, %rax
	jb	.Lloop4

.Lskip4:
	/* ---- scalar tail ---- */
	cmpq	%rdi, %rax
	jae	.Lend

	.align	16
.Lloop1:
	vmovsd	(%rsi,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%rdx,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx,%rax,8)
	addq	$1, %rax
	cmpq	%rdi, %rax
	jb	.Lloop1

.Lend:
	vzeroupper
.Ldone:
	ret

	.size	axpy, .-axpy
	.section	.note.GNU-stack,"",@progbits
