/*
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A);
 *
 * System V AMD64:
 *   n     %rdi        m     %rsi
 *   alpha %xmm0       beta  %xmm1
 *   C     %rdx        A     %rcx
 */

	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	pushq	%rbx

	movq	%rsi, %rbx
	andq	$-4, %rbx		/* rbx = m & ~3  (vector part length) */
	movq	%rdx, %r9		/* r9  = C + i*n  (current row of C)   */
	movq	%rcx, %r8		/* r8  = A + i*m  (current row of A)   */
	xorl	%edx, %edx		/* i   = 0 */

	.p2align 4
.Lrow:					/* for i = 0 .. n-1 */
	movq	%rcx, %r10		/* r10 = A + j*m    */
	xorl	%r11d, %r11d		/* j   = 0 */

	.p2align 4
.Lcol:					/* for j = 0 .. i   */
	vxorpd	%ymm2, %ymm2, %ymm2	/* ymm2 = 0 (4-lane accumulator) */
	xorl	%eax, %eax		/* k = 0 */
	testq	%rbx, %rbx
	jz	.Lreduce

	.p2align 4
.Lvec:					/* for k = 0 .. rbx-1 step 4 */
	vmovupd	(%r8,%rax,8), %ymm3
	vmulpd	(%r10,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$4, %rax
	cmpq	%rbx, %rax
	jb	.Lvec

	.p2align 4
.Lreduce:				/* horizontal sum of ymm2 -> xmm2 */
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2	/* [a0+a2, a1+a3]                */
	vshufpd	$1, %xmm2, %xmm2, %xmm3	/* [a1+a3, a0+a2]                */
	vaddsd	%xmm3, %xmm2, %xmm2	/* scalar dot product            */

	cmpq	%rsi, %rax		/* scalar tail k = rbx .. m-1    */
	jae	.Lupdate

	.p2align 4
.Lsca:
	vmovsd	(%r8,%rax,8), %xmm3
	vmulsd	(%r10,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	addq	$1, %rax
	cmpq	%rsi, %rax
	jb	.Lsca

.Lupdate:				/* C[i][j] = beta*C[i][j] + alpha*d */
	vmulsd	%xmm0, %xmm2, %xmm2
	vmulsd	(%r9,%r11,8), %xmm1, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm3
	vmovsd	%xmm3, (%r9,%r11,8)

	leaq	(%r10,%rsi,8), %r10	/* next row of A (row j+1) */
	incq	%r11
	cmpq	%rdx, %r11		/* j <= i ? */
	jbe	.Lcol

	leaq	(%r9,%rdi,8), %r9	/* next row of C */
	leaq	(%r8,%rsi,8), %r8	/* next row of A */
	incq	%rdx
	cmpq	%rdi, %rdx		/* i < n ? */
	jb	.Lrow

	vzeroupper
	popq	%rbx
	ret
	.size	syrk, .-syrk

	.section	.note.GNU-stack,"",@progbits
