/*  gesummv:  y = alpha * (A * x) + beta * (B * x)
 *
 *  System V AMD64 ABI arguments:
 *      n     : rdi          alpha : xmm0
 *      A     : rsi          beta  : xmm1
 *      B     : rdx
 *      tmp   : rcx
 *      x     : r8
 *      y     : r9
 *
 *  A and B are n x n, row-major: element (i,j) at base + 8*(i*n + j).
 *  tmp/x/y have n elements.  tmp is used as scratch, y is overwritten.
 *
 *  Uses AVX (256-bit) only; no AVX-512, no external calls.
 */

	.text
	.p2align 4
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	/* rax = n & ~3 : end of the vectorised part of each row       */
	movq	%rdi, %rax
	andq	$-4, %rax

	xorl	%r10d, %r10d			/* i = 0                     */

.Lrow:
	vxorpd	%ymm2, %ymm2, %ymm2		/* accumulator for A row    */
	vxorpd	%ymm3, %ymm3, %ymm3		/* accumulator for B row    */

	/* ---- vector part: j = 0,4,8,... < n & ~3 ------------------- */
	xorl	%r11d, %r11d			/* j = 0                    */
	cmpq	%rax, %r11
	jae	.Lvec_done

.Lvec:
	vmovupd	(%r8,%r11,8), %ymm4		/* x[j..j+3]                */
	vmovupd	(%rsi,%r11,8), %ymm5		/* A[i][j..j+3]             */
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	vmovupd	(%rdx,%r11,8), %ymm5		/* B[i][j..j+3]             */
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3
	addq	$4, %r11
	cmpq	%rax, %r11
	jb	.Lvec

.Lvec_done:
	/* ---- horizontal reduce ymm2 -> xmm2, ymm3 -> xmm3 --------- */
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2
	vextractf128	$1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vhaddpd	%xmm3, %xmm3, %xmm3

	/* ---- scalar tail: j = (n&~3) .. n-1 ----------------------- */
	cmpq	%rdi, %r11
	jae	.Lscal_done

.Lscal:
	vmovsd	(%rsi,%r11,8), %xmm4
	vmulsd	(%r8,%r11,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2
	vmovsd	(%rdx,%r11,8), %xmm4
	vmulsd	(%r8,%r11,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	incq	%r11
	cmpq	%rdi, %r11
	jb	.Lscal

.Lscal_done:
	vmovsd	%xmm2, (%rcx,%r10,8)		/* tmp[i] = (A*x)[i]        */
	vmulsd	%xmm0, %xmm2, %xmm4		/* alpha * (A*x)[i]         */
	vmulsd	%xmm1, %xmm3, %xmm5		/* beta  * (B*x)[i]         */
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r9,%r10,8)		/* y[i] = ...               */

	leaq	(%rsi,%rdi,8), %rsi		/* next row of A            */
	leaq	(%rdx,%rdi,8), %rdx		/* next row of B            */

	incq	%r10
	cmpq	%rdi, %r10
	jb	.Lrow

	vzeroupper
	ret

	.size	gesummv, .-gesummv
	.section	.note.GNU-stack,"",@progbits
