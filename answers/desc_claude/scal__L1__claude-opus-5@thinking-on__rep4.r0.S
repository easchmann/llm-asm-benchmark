/* scal: x[i] <- a * x[i], i = 0..n-1
 *
 * System V AMD64 ABI:
 *   %rdi  = n     (long)
 *   %xmm0 = a     (double)
 *   %rsi  = x     (double *)
 *
 * Requires SSE2/AVX/AVX2 (no AVX-512).
 */

	.text
	.globl	scal
	.type	scal, @function
scal:
	testq	%rdi, %rdi
	jle	.Ldone

	/* broadcast the scalar a across ymm1 (AVX2 reg form) */
	vbroadcastsd	%xmm0, %ymm1

	xorq	%rcx, %rcx		/* i = 0 */

	/* ---- main loop: 16 doubles per iteration ---- */
	movq	%rdi, %rdx
	andq	$-16, %rdx		/* rdx = n & ~15 */
	jz	.L8

.L16loop:
	vmulpd	  (%rsi,%rcx,8), %ymm1, %ymm2
	vmulpd	32(%rsi,%rcx,8), %ymm1, %ymm3
	vmulpd	64(%rsi,%rcx,8), %ymm1, %ymm4
	vmulpd	96(%rsi,%rcx,8), %ymm1, %ymm5
	vmovupd	%ymm2,   (%rsi,%rcx,8)
	vmovupd	%ymm3, 32(%rsi,%rcx,8)
	vmovupd	%ymm4, 64(%rsi,%rcx,8)
	vmovupd	%ymm5, 96(%rsi,%rcx,8)
	addq	$16, %rcx
	cmpq	%rdx, %rcx
	jb	.L16loop

.L8:
	movq	%rdi, %rdx
	subq	%rcx, %rdx		/* rdx = remaining elements */

	cmpq	$8, %rdx
	jb	.L4
	vmulpd	  (%rsi,%rcx,8), %ymm1, %ymm2
	vmulpd	32(%rsi,%rcx,8), %ymm1, %ymm3
	vmovupd	%ymm2,   (%rsi,%rcx,8)
	vmovupd	%ymm3, 32(%rsi,%rcx,8)
	addq	$8, %rcx
	subq	$8, %rdx

.L4:
	cmpq	$4, %rdx
	jb	.L2
	vmulpd	(%rsi,%rcx,8), %ymm1, %ymm2
	vmovupd	%ymm2, (%rsi,%rcx,8)
	addq	$4, %rcx
	subq	$4, %rdx

.L2:
	cmpq	$2, %rdx
	jb	.Ltail
	vmulpd	(%rsi,%rcx,8), %xmm1, %xmm2
	vmovupd	%xmm2, (%rsi,%rcx,8)
	addq	$2, %rcx
	subq	$2, %rdx

.Ltail:
	testq	%rdx, %rdx
	jz	.Lend
	vmulsd	(%rsi,%rcx,8), %xmm1, %xmm2
	vmovsd	%xmm2, (%rsi,%rcx,8)

.Lend:
	vzeroupper
.Ldone:
	ret

	.size	scal, .-scal
	.section	.note.GNU-stack,"",@progbits
