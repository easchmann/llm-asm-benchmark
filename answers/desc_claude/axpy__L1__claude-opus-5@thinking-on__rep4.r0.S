/* axpy: y[i] <- a * x[i] + y[i]
 *
 * System V AMD64 arguments:
 *   %rdi  = n      (long, >= 1)
 *   %xmm0 = a      (double)
 *   %rsi  = x      (const double *)
 *   %rdx  = y      (double *)
 *
 * Uses AVX / AVX2 only (no AVX-512, no FMA).
 */

	.text
	.globl	axpy
	.type	axpy, @function
	.align	16
axpy:
	testq	%rdi, %rdi
	jle	.Lret				/* defensive: nothing to do	*/

	vbroadcastsd %xmm0, %ymm0		/* ymm0 = {a,a,a,a}  (AVX2)	*/
	xorl	%ecx, %ecx			/* i = 0			*/

	/* ---- main loop: 16 doubles (4 x ymm) per iteration ---- */
	movq	%rdi, %r8
	andq	$-16, %r8			/* r8 = n & ~15			*/
	jz	.Lquad_setup

	.align	16
.Lloop16:
	vmovupd	  (%rsi,%rcx,8), %ymm1
	vmovupd	32(%rsi,%rcx,8), %ymm2
	vmovupd	64(%rsi,%rcx,8), %ymm3
	vmovupd	96(%rsi,%rcx,8), %ymm4

	vmulpd	%ymm0, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm2, %ymm2
	vmulpd	%ymm0, %ymm3, %ymm3
	vmulpd	%ymm0, %ymm4, %ymm4

	vaddpd	  (%rdx,%rcx,8), %ymm1, %ymm1
	vaddpd	32(%rdx,%rcx,8), %ymm2, %ymm2
	vaddpd	64(%rdx,%rcx,8), %ymm3, %ymm3
	vaddpd	96(%rdx,%rcx,8), %ymm4, %ymm4

	vmovupd	%ymm1,   (%rdx,%rcx,8)
	vmovupd	%ymm2, 32(%rdx,%rcx,8)
	vmovupd	%ymm3, 64(%rdx,%rcx,8)
	vmovupd	%ymm4, 96(%rdx,%rcx,8)

	addq	$16, %rcx
	cmpq	%r8, %rcx
	jb	.Lloop16

	/* ---- 4 doubles (1 x ymm) per iteration ---- */
.Lquad_setup:
	movq	%rdi, %r8
	andq	$-4, %r8			/* r8 = n & ~3			*/
	cmpq	%r8, %rcx
	jae	.Lscalar_setup

	.align	16
.Lloop4:
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%rdx,%rcx,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx,%rcx,8)
	addq	$4, %rcx
	cmpq	%r8, %rcx
	jb	.Lloop4

	/* ---- scalar tail: 0..3 elements ---- */
.Lscalar_setup:
	cmpq	%rdi, %rcx
	jae	.Ldone

	.align	16
.Lloop1:
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1		/* low lane of ymm0 holds a	*/
	vaddsd	(%rdx,%rcx,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx,%rcx,8)
	addq	$1, %rcx
	cmpq	%rdi, %rcx
	jb	.Lloop1

.Ldone:
	vzeroupper
.Lret:
	ret

	.size	axpy, .-axpy
	.section	.note.GNU-stack,"",@progbits
