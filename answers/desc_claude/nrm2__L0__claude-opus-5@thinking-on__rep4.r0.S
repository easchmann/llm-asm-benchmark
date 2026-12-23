/* call-id: 411996
 *
 * double nrm2(long n, const double *x)
 *   n -> %rdi, x -> %rsi, result -> %xmm0
 *
 * Computes sqrt(sum_{i=0}^{n-1} x[i]*x[i]).
 *
 * The accumulation is performed strictly in increasing index order with
 * one scalar accumulator, so the result is bit-for-bit identical to the
 * reference C code (no reassociation, no FMA contraction).  The loop is
 * unrolled by four so that the four independent multiplies can issue in
 * parallel while the (serial) add chain remains in source order.
 */

	.text
	.globl	nrm2
	.type	nrm2, @function
	.p2align 4
nrm2:
	xorpd	%xmm0, %xmm0		/* s = 0.0 */
	testq	%rdi, %rdi
	jle	.Ldone			/* n <= 0 -> sqrt(0.0) = 0.0 */

	xorl	%ecx, %ecx		/* i = 0 */
	cmpq	$4, %rdi
	jb	.Ltail_check

	movq	%rdi, %rax
	andq	$-4, %rax		/* rax = n & ~3 : end of unrolled part */

	.p2align 4
.Lloop4:
	movsd	(%rsi,%rcx,8), %xmm1
	movsd	8(%rsi,%rcx,8), %xmm2
	movsd	16(%rsi,%rcx,8), %xmm3
	movsd	24(%rsi,%rcx,8), %xmm4
	mulsd	%xmm1, %xmm1
	mulsd	%xmm2, %xmm2
	mulsd	%xmm3, %xmm3
	mulsd	%xmm4, %xmm4
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0
	addsd	%xmm4, %xmm0
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lloop4

.Ltail_check:
	cmpq	%rdi, %rcx
	jae	.Ldone

	.p2align 4
.Ltail:
	movsd	(%rsi,%rcx,8), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	addq	$1, %rcx
	cmpq	%rdi, %rcx
	jb	.Ltail

.Ldone:
	sqrtsd	%xmm0, %xmm0
	ret

	.size	nrm2, .-nrm2
	.section	.note.GNU-stack,"",@progbits
