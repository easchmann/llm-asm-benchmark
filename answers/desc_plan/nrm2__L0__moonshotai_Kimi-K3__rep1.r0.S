/*
 * double nrm2(long n, const double *x)
 *
 * System V AMD64: rdi = n, rsi = x, result returned in xmm0.
 * Computes sqrt( sum_{i=0}^{n-1} x[i]*x[i] ).
 *
 * Strategy:
 *   - four 256-bit accumulators (16 doubles per main-loop iteration)
 *   - a 4-wide loop for the rest of the multiple-of-4 part
 *   - tree horizontal reduction down to one scalar
 *   - scalar loop for the final n & 3 elements
 *   - hardware vsqrtsd, vzeroupper, ret
 *
 * Only SSE2/AVX1 (VEX) instructions are used; no calls, and no
 * callee-saved registers are touched.
 */

	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	/* precomputed pointer limits, all derived from n and x */
	leaq	(%rsi,%rdi,8), %rax	/* rax = end     = x + n             */
	movq	%rdi, %rcx
	andq	$-16, %rcx
	leaq	(%rsi,%rcx,8), %rcx	/* rcx = limit16 = x + (n & -16)     */
	movq	%rdi, %rdx
	andq	$-4, %rdx
	leaq	(%rsi,%rdx,8), %rdx	/* rdx = limit4  = x + (n & -4)      */

	vxorpd	%ymm0, %ymm0, %ymm0	/* acc0 */
	vxorpd	%ymm1, %ymm1, %ymm1	/* acc1 */
	vxorpd	%ymm2, %ymm2, %ymm2	/* acc2 */
	vxorpd	%ymm3, %ymm3, %ymm3	/* acc3 */

	/* main loop: 16 doubles per iteration, while p < limit16 */
	cmpq	%rcx, %rsi
	jae	.Lmain_done
	.p2align 4
.Lmain_loop:
	vmovupd	0(%rsi), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0	/* acc0 += t0*t0      */
	vmovupd	32(%rsi), %ymm5
	vmulpd	%ymm5, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1	/* acc1 += t1*t1      */
	vmovupd	64(%rsi), %ymm6
	vmulpd	%ymm6, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2	/* acc2 += t2*t2      */
	vmovupd	96(%rsi), %ymm7
	vmulpd	%ymm7, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm3, %ymm3	/* acc3 += t3*t3      */
	addq	$128, %rsi		/* p += 16 doubles    */
	cmpq	%rcx, %rsi
	jb	.Lmain_loop
.Lmain_done:

	/* 4-wide loop: 4 doubles per iteration, while p < limit4 */
	cmpq	%rdx, %rsi
	jae	.Lvec4_done
.Lvec4_loop:
	vmovupd	0(%rsi), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$32, %rsi		/* p += 4 doubles     */
	cmpq	%rdx, %rsi
	jb	.Lvec4_loop
.Lvec4_done:

	/* horizontal reduction: ymm0..ymm3 -> one scalar in xmm0 */
	vaddpd	%ymm1, %ymm0, %ymm0	/* acc0 += acc1       */
	vaddpd	%ymm3, %ymm2, %ymm2	/* acc2 += acc3       */
	vaddpd	%ymm2, %ymm0, %ymm0	/* acc0 += acc2       */
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	/* 2 partial sums     */
	vunpckhpd %xmm0, %xmm0, %xmm1	/* xmm1 low = high double of xmm0 */
	vaddsd	%xmm1, %xmm0, %xmm0	/* xmm0 low = total   */

	/* scalar tail: the final n & 3 elements, while p < end */
	cmpq	%rax, %rsi
	jae	.Ltail_done
.Ltail_loop:
	vmovsd	0(%rsi), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	/* sum += x[i]*x[i]   */
	addq	$8, %rsi
	cmpq	%rax, %rsi
	jb	.Ltail_loop
.Ltail_done:

	vsqrtsd	%xmm0, %xmm0, %xmm0	/* result = sqrt(sum) */
	vzeroupper
	ret
	.size	nrm2, .-nrm2

	.section .note.GNU-stack,"",@progbits
