/*
 * void bicg(long m, long n, const double *A,
 *           double *s, double *q,
 *           const double *p, const double *r);
 *
 * A is an n x m matrix stored row-major: A[i][j] == A[i*m + j].
 * s, p have m elements; q, r have n elements.
 *
 *     s[*] = 0
 *     for i in 0..n-1:
 *         q[i] = sum_j A[i][j] * p[j]
 *         for j in 0..m-1: s[j] += r[i] * A[i][j]
 *
 * Each row is processed with a fused inner loop: one pass over the row
 * accumulates the reduction for q[i] and updates s[] in place.
 *
 * Register map (main level, all callee-saved regs are pushed):
 *   %rbx  = m                    %r12 = remaining rows (n)
 *   %r13  = A row pointer        %r14 = p base pointer
 *   %r15  = s base pointer       %rdi = q write pointer
 *   %rsi  = r read pointer       7th argument r is at 48(%rsp)
 * Register map (inner loops):
 *   %r10 = A walk, %r8 = p walk, %r9 = s walk,
 *   %rcx = 16-element chunk counter, %rax = scalar tail counter,
 *   %ymm8 = r[i] broadcast, %ymm0,%ymm1,%ymm9,%ymm10 = dot accumulators
 *
 * Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512),
 * all loads/stores are unaligned (vmovupd/vmovsd) and no function is called.
 */

	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Argument marshalling; the 7th argument (r) is at 48(%rsp)
	   after the five pushes above. */
	movq	%rdi, %rbx		/* m              */
	movq	%rsi, %r12		/* n              */
	movq	%rdx, %r13		/* A              */
	movq	%rcx, %r15		/* s              */
	movq	%r8,  %rdi		/* q (walk ptr)   */
	movq	%r9,  %r14		/* p              */
	movq	48(%rsp), %rsi		/* r (walk ptr)   */

	/* ---------------------------------------------------------- */
	/* s[0..m-1] = 0                                                */
	/* Each vector iteration writes 8 doubles (64 bytes).           */
	/* ---------------------------------------------------------- */
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%r15, %r10		/* store pointer  */
	movq	%rbx, %rax
	shrq	$3, %rax		/* m / 8          */
	jz	.Lzero_tail
.Lzero_vec:
	vmovupd	%ymm0, 0(%r10)		/* 4 doubles      */
	vmovupd	%ymm0, 32(%r10)		/* 4 doubles      */
	addq	$64, %r10
	decq	%rax
	jnz	.Lzero_vec
.Lzero_tail:
	movq	%rbx, %rax
	andq	$7, %rax		/* m % 8          */
	jz	.Lzero_done
.Lzero_scal:
	vmovsd	%xmm0, 0(%r10)
	addq	$8, %r10
	decq	%rax
	jnz	.Lzero_scal
.Lzero_done:

	/* ---------------------------------------------------------- */
	/* Row loop                                                     */
	/* ---------------------------------------------------------- */
	testq	%r12, %r12
	jz	.Lret

.Lrow:
	vbroadcastsd	0(%rsi), %ymm8		/* ymm8 <- r[i]          */

	vxorpd	%ymm0,  %ymm0,  %ymm0		/* dot accumulators      */
	vxorpd	%ymm1,  %ymm1,  %ymm1
	vxorpd	%ymm9,  %ymm9,  %ymm9
	vxorpd	%ymm10, %ymm10, %ymm10

	movq	%r13, %r10			/* &A[i][0]              */
	movq	%r14, %r8			/* &p[0]                 */
	movq	%r15, %r9			/* &s[0]                 */

	movq	%rbx, %rcx
	shrq	$4, %rcx			/* m / 16                */
	jz	.Lreduce

	.p2align 4
.Lvec:
	/* ---- elements j+0 .. j+7 ---- */
	vmovupd	0(%r10), %ymm4			/* A j..j+3              */
	vmovupd	32(%r10), %ymm5			/* A j+4..j+7            */
	vmovupd	0(%r8), %ymm6			/* p j..j+3              */
	vmovupd	32(%r8), %ymm7			/* p j+4..j+7            */
	vmulpd	%ymm6, %ymm4, %ymm6		/* A*p                   */
	vmulpd	%ymm7, %ymm5, %ymm7
	vaddpd	%ymm6, %ymm0, %ymm0		/* dot                   */
	vaddpd	%ymm7, %ymm1, %ymm1
	vmovupd	0(%r9), %ymm2			/* s j..j+3              */
	vmovupd	32(%r9), %ymm3			/* s j+4..j+7            */
	vmulpd	%ymm8, %ymm4, %ymm4		/* r[i]*A                */
	vmulpd	%ymm8, %ymm5, %ymm5
	vaddpd	%ymm4, %ymm2, %ymm2		/* s += r[i]*A           */
	vaddpd	%ymm5, %ymm3, %ymm3
	vmovupd	%ymm2, 0(%r9)
	vmovupd	%ymm3, 32(%r9)

	/* ---- elements j+8 .. j+15 ---- */
	vmovupd	64(%r10), %ymm4
	vmovupd	96(%r10), %ymm5
	vmovupd	64(%r8), %ymm6
	vmovupd	96(%r8), %ymm7
	vmulpd	%ymm6, %ymm4, %ymm6
	vmulpd	%ymm7, %ymm5, %ymm7
	vaddpd	%ymm6, %ymm9, %ymm9
	vaddpd	%ymm7, %ymm10, %ymm10
	vmovupd	64(%r9), %ymm2
	vmovupd	96(%r9), %ymm3
	vmulpd	%ymm8, %ymm4, %ymm4
	vmulpd	%ymm8, %ymm5, %ymm5
	vaddpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm5, %ymm3, %ymm3
	vmovupd	%ymm2, 64(%r9)
	vmovupd	%ymm3, 96(%r9)

	addq	$128, %r10
	addq	$128, %r8
	addq	$128, %r9
	decq	%rcx
	jnz	.Lvec

.Lreduce:
	/* Horizontal reduction of the four dot accumulators. */
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm10, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0		/* [a+b, c+d]            */
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0		/* total dot in bits 63:0*/

	/* ---- scalar tail: m % 16 elements ---- */
	movq	%rbx, %rax
	andq	$15, %rax
	jz	.Lqstore
.Ltail:
	vmovsd	0(%r10), %xmm2			/* a = A[i][j]           */
	vmovsd	0(%r8), %xmm3			/* p[j]                  */
	vmovsd	0(%r9), %xmm4			/* s[j]                  */
	vmulsd	%xmm3, %xmm2, %xmm5		/* a*p[j]                */
	vaddsd	%xmm5, %xmm0, %xmm0		/* dot                   */
	vmulsd	%xmm8, %xmm2, %xmm2		/* r[i]*a                */
	vaddsd	%xmm2, %xmm4, %xmm4		/* s[j] + r[i]*a         */
	vmovsd	%xmm4, 0(%r9)
	addq	$8, %r10
	addq	$8, %r8
	addq	$8, %r9
	decq	%rax
	jnz	.Ltail

.Lqstore:
	vmovsd	%xmm0, 0(%rdi)			/* q[i] = dot            */
	addq	$8, %rdi			/* next q                */
	addq	$8, %rsi			/* next r                */
	leaq	(%r13,%rbx,8), %r13		/* next A row            */
	decq	%r12
	jnz	.Lrow

.Lret:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
