/* spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 * SysV AMD64: rdi = n, rsi = q, xmm0 = tiny, rdx = shock.
 * Scalar SSE2 implementation; no calls, no AVX-512.
 *
 * Cell k (k = -1..n) starts at q + 56*(k+1) bytes.
 * Loop register r10 points at cell i-1, r11 at cell i, r8 at cell i+1.
 * Field offsets: rho +0, u +8, p +32, gamma +40.
 */

	.section .rodata
	.balign 16
.Labsmask:
	.quad 0x7fffffffffffffff, 0x7fffffffffffffff
	.balign 8
.Lhalf:
	.double 0.5
.Lnegtenth:
	.double -0.1

	.text
	.globl spark_shockdetect
	.type spark_shockdetect, @function

/* SOUND out, cell
 *   out = sqrt(gamma * p / max(rho, tiny))
 * Uses xmm5 as scratch and xmm15 holding tiny.
 */
	.macro SOUND out, cell
	movsd	0(\cell), %xmm5		/* rho */
	maxsd	%xmm15, %xmm5		/* max(rho, tiny) */
	movsd	40(\cell), \out		/* gamma */
	mulsd	32(\cell), \out		/* gamma * p */
	divsd	%xmm5, \out		/* gamma * p / rho' */
	sqrtsd	\out, \out		/* sound speed */
	.endm

spark_shockdetect:
	testq	%rdi, %rdi
	jle	.Ldone

	movq	%rdx, %r9		/* shock base */
	movapd	%xmm0, %xmm15		/* tiny */
	xorl	%ecx, %ecx		/* i = 0 */
	movq	%rsi, %r10		/* cell i-1 pointer (cell -1 at q) */

.Lloop:
	leaq	56(%r10), %r11		/* cell i   */
	leaq	112(%r10), %r8		/* cell i+1 */

	/* Condition 1: 0.5*|p(i+1)-p(i-1)| >= 0.5*min(p(i-1),p(i),p(i+1)) */
	movsd	32(%r10), %xmm1		/* p(i-1) */
	minsd	32(%r11), %xmm1
	minsd	32(%r8), %xmm1		/* minp */
	movsd	32(%r8), %xmm2		/* p(i+1) */
	subsd	32(%r10), %xmm2		/* p(i+1)-p(i-1) */
	andpd	.Labsmask(%rip), %xmm2	/* |dp| */
	mulsd	.Lhalf(%rip), %xmm2	/* 0.5*|dp| */
	mulsd	.Lhalf(%rip), %xmm1	/* 0.5*minp */
	comisd	%xmm1, %xmm2		/* CF=0 iff 0.5|dp| >= 0.5minp */
	jb	.Lzero

	/* Condition 2: 0.5*(u(i+1)-u(i-1)) <= -0.1*min(c(i-1),c(i),c(i+1)) */
	SOUND	%xmm3, %r10		/* c(i-1) */
	SOUND	%xmm4, %r11		/* c(i)   */
	SOUND	%xmm6, %r8		/* c(i+1) */
	minsd	%xmm4, %xmm3
	minsd	%xmm6, %xmm3		/* minc */
	mulsd	.Lnegtenth(%rip), %xmm3	/* thr = -0.1*minc */

	movsd	8(%r8), %xmm7		/* u(i+1) */
	subsd	8(%r10), %xmm7		/* u(i+1)-u(i-1) */
	mulsd	.Lhalf(%rip), %xmm7	/* halfdu */

	comisd	%xmm7, %xmm3		/* CF=0 iff thr >= halfdu */
	jae	.Lone

.Lzero:
	movq	$0, (%r9,%rcx,8)
	jmp	.Lnext

.Lone:
	movq	$1, (%r9,%rcx,8)

.Lnext:
	addq	$1, %rcx
	addq	$56, %r10
	cmpq	%rdi, %rcx
	jl	.Lloop

.Ldone:
	ret

	.size spark_shockdetect, .-spark_shockdetect

	.section .note.GNU-stack,"",@progbits
