/* trmv: y = L * x  (L lower-triangular, row-major, n x n)
 *
 * void trmv(long n, const double *L, const double *x, double *y)
 *   rdi = n, rsi = L, rdx = x, rcx = y
 *
 * For row i only elements L[i*n + 0 .. i*n + i] are ever touched,
 * so the arbitrary values above the diagonal are never loaded.
 */

	.text
	.globl	trmv
	.type	trmv, @function
	.p2align 4
trmv:
	testq	%rdi, %rdi
	jle	.Ldone

	xorq	%r8, %r8		/* i = 0            */
	movq	%rsi, %r9		/* row ptr = L      */

	.p2align 4
.Lrow:
	leaq	1(%r8), %r10		/* len = i + 1      */

	vxorpd	%xmm0, %xmm0, %xmm0	/* 4 accumulators   */
	vxorpd	%xmm1, %xmm1, %xmm1
	vxorpd	%xmm2, %xmm2, %xmm2
	vxorpd	%xmm3, %xmm3, %xmm3
	xorq	%rax, %rax		/* j = 0            */

	/* ---- main loop: 16 doubles per iteration ---- */
	movq	%r10, %r11
	andq	$-16, %r11
	je	.Lskip16

	.p2align 4
.Lloop16:
	vmovupd	(%r9,%rax,8), %ymm4
	vmovupd	32(%r9,%rax,8), %ymm5
	vmovupd	64(%r9,%rax,8), %ymm6
	vmovupd	96(%r9,%rax,8), %ymm7
	vmulpd	(%rdx,%rax,8), %ymm4, %ymm4
	vmulpd	32(%rdx,%rax,8), %ymm5, %ymm5
	vmulpd	64(%rdx,%rax,8), %ymm6, %ymm6
	vmulpd	96(%rdx,%rax,8), %ymm7, %ymm7
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3
	addq	$16, %rax
	cmpq	%r11, %rax
	jb	.Lloop16

.Lskip16:
	/* ---- 4 doubles per iteration ---- */
	movq	%r10, %r11
	andq	$-4, %r11
	cmpq	%r11, %rax
	jae	.Lskip4

	.p2align 4
.Lloop4:
	vmovupd	(%r9,%rax,8), %ymm4
	vmulpd	(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$4, %rax
	cmpq	%r11, %rax
	jb	.Lloop4

.Lskip4:
	/* ---- horizontal reduction ---- */
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	/* ---- scalar remainder (0..3 elements) ---- */
	cmpq	%r10, %rax
	jae	.Lstore

	.p2align 4
.Ltail:
	vmovsd	(%r9,%rax,8), %xmm4
	vmulsd	(%rdx,%rax,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	addq	$1, %rax
	cmpq	%r10, %rax
	jb	.Ltail

.Lstore:
	vmovsd	%xmm0, (%rcx,%r8,8)
	leaq	(%r9,%rdi,8), %r9	/* next row         */
	addq	$1, %r8
	cmpq	%rdi, %r8
	jb	.Lrow

.Ldone:
	vzeroupper
	ret
	.size	trmv, .-trmv
	.section	.note.GNU-stack,"",@progbits
