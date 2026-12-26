/*
 * double nrm2(long n, const double *x);
 *
 * Computes sqrt( sum_{i=0}^{n-1} x[i]*x[i] ).
 *
 * System V AMD64 ABI:
 *   n  -> %rdi
 *   x  -> %rsi
 *   result returned in %xmm0
 *
 * Uses AVX (256-bit) for a blocked 4-lane accumulation and scalar SSE2/AVX
 * for the remainder. No calls, no callee-saved registers.
 *
 * GNU as, AT&T syntax, x86-64 Linux.
 */

	.text
	.globl	nrm2
	.type	nrm2, @function
	.p2align 4
nrm2:
	/* %rax = n & ~3  : number of elements handled by the vector loop */
	movq	%rdi, %rax
	andq	$-4, %rax

	/* %rcx = i = 0, ymm0 = vector accumulator = 0 */
	xorl	%ecx, %ecx
	vpxor	%ymm0, %ymm0, %ymm0

	/* nothing to do in the vector loop when n < 4 */
	testq	%rax, %rax
	je	.Lreduce

	/* ---- vector loop: 4 doubles per iteration ---- */
	.p2align 4
.Lvloop:
	vmovupd	(%rsi,%rcx,8), %ymm1		/* ymm1 = x[i..i+3] (unaligned ok) */
	vmulpd	%ymm1, %ymm1, %ymm1		/* squares                    */
	vaddpd	%ymm1, %ymm0, %ymm0		/* accumulate                 */
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lvloop

	/* ---- horizontal reduction of ymm0 into xmm0 lane 0 ---- */
.Lreduce:
	vextractf128	$1, %ymm0, %xmm1	/* xmm1 = lanes 2,3             */
	vaddpd	%xmm1, %xmm0, %xmm0		/* lanes 0..3: (0+2),(1+3)      */
	vshufpd	$1, %xmm0, %xmm0, %xmm1		/* xmm1 = [(1+3), (0+2)]        */
	vaddsd	%xmm1, %xmm0, %xmm0		/* total so far in lane 0       */

	/* ---- scalar tail: remaining (n & 3) elements ---- */
	.p2align 4
.Lsloop:
	cmpq	%rdi, %rcx
	jae	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$1, %rcx
	jmp	.Lsloop

.Ldone:
	/* result = sqrt(s) in %xmm0 */
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret

	.size	nrm2, .-nrm2

	.section .note.GNU-stack,"",@progbits
