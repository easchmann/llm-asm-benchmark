	.text
	.globl	lower_bound
	.type	lower_bound, @function

/* void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * Branchless binary search per query.  Four queries at a time are
 * processed with AVX2 (VPGATHERQQ supplies the four independent
 * probes); the remaining q & 3 queries use a scalar CMOV loop.
 */
	.p2align 4
lower_bound:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	movq	%rdx, %r14
	shrq	$2, %r14			/* r14 = number of 4-query groups */
	je	.Ltail_setup

	/* Vector constants (built once). */
	vpxor	%ymm12, %ymm12, %ymm12		/* zero */
	vpcmpeqd %ymm8, %ymm8, %ymm8		/* all-ones ... */
	vpsrlq	$63, %ymm8, %ymm8		/* ... shifted to 1 per qword */

	.p2align 4
.Lgroup_loop:
	vmovdqu	(%rcx), %ymm0			/* 4 keys */
	vpxor	%ymm1, %ymm1, %ymm1		/* first = 0 (all lanes) */
	vmovq	%rdi, %xmm2
	vpbroadcastq %xmm2, %ymm2		/* len = n (all lanes) */

	.p2align 4
.Lsearch_loop:
	vpcmpgtq %ymm12, %ymm2, %ymm6		/* ymm6 = (len > 0) per lane */
	vptest	%ymm6, %ymm6
	je	.Lgroup_done			/* no active lane left */
	vpsrlq	$1, %ymm2, %ymm3		/* half = len >> 1 */
	vpaddq	%ymm3, %ymm1, %ymm9		/* mid = first + half (elements) */
	vmovdqa	%ymm6, %ymm7			/* gather destroys its mask */
	vpgatherqq %ymm7, (%rsi,%ymm9,8), %ymm4	/* probe = sorted[mid] */
	vpcmpgtq %ymm4, %ymm0, %ymm5		/* cond = (key > probe), signed */
	vpand	%ymm6, %ymm5, %ymm5		/* freeze finished lanes */
	vpaddq	%ymm8, %ymm3, %ymm11		/* half + 1 */
	vpaddq	%ymm11, %ymm1, %ymm10		/* cand first = first+half+1 */
	vpsubq	%ymm11, %ymm2, %ymm11		/* cand len   = len-half-1 */
	vpblendvb %ymm5, %ymm10, %ymm1, %ymm1	/* first = cond ? cand : first */
	vpblendvb %ymm5, %ymm11, %ymm3, %ymm2	/* len   = cond ? cand : half  */
	jmp	.Lsearch_loop

.Lgroup_done:
	vmovdqu	%ymm1, (%r8)			/* 4 result indices (0..n) */
	addq	$32, %rcx
	addq	$32, %r8
	decq	%r14
	jne	.Lgroup_loop

	vzeroupper

.Ltail_setup:
	movq	%rdx, %r14
	andq	$3, %r14			/* remaining queries (incl. q<4) */
	je	.Ldone

	.p2align 4
.Lscalar_loop:
	movq	(%rcx), %rbx			/* key */
	addq	$8, %rcx
	movq	%rsi, %r9			/* first, as byte pointer */
	movq	%rdi, %r10			/* len */

	.p2align 4
.Lbin_loop:
	movq	%r10, %r11
	shrq	$1, %r11			/* half = len >> 1 */
	movq	(%r9,%r11,8), %rax		/* probe = sorted[first+half] */
	leaq	8(%r9,%r11,8), %r12		/* cand first = first+half+1 */
	leaq	-1(%r10), %r13
	subq	%r11, %r13			/* cand len = len-half-1 */
	cmpq	%rbx, %rax			/* flags: probe < key (signed) */
	movq	%r11, %r10			/* len = half (left case) */
	cmovlq	%r12, %r9			/* right case: first = cand first */
	cmovlq	%r13, %r10			/* right case: len = cand len */
	testq	%r10, %r10
	jne	.Lbin_loop

	movq	%r9, %rax
	subq	%rsi, %rax			/* byte offset of first */
	sarq	$3, %rax			/* index = offset / 8 */
	movq	%rax, (%r8)
	addq	$8, %r8
	decq	%r14
	jne	.Lscalar_loop

.Ldone:
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	lower_bound, .-lower_bound
	.section .note.GNU-stack,"",@progbits
