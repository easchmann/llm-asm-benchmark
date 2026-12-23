/*
 * double nrm2(long n, const double *x);
 *
 * Computes the Euclidean norm  ||x||_2 = sqrt( sum_i x[i]^2 ).
 *
 * Linux x86-64, System V ABI.  Uses AVX / SSE2 only (no AVX-512),
 * calls no other function.
 */

	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	/* rdi = n, rsi = x, result in xmm0 */
	vpxor		%xmm0, %xmm0, %xmm0	/* ymm0 = 0.0 (4-lane accumulator) */

	movq		%rdi, %rax
	andq		$-4, %rax		/* rax = n & ~3 : vector trip count  */
	xorl		%ecx, %ecx		/* rcx = i                            */

	/*
	 * Vector part: i = 0 .. rax-1 in steps of 4.
	 * ymm1 = x[i..i+3]^2 ; ymm0 += ymm1
	 */
	.p2align 4
.Lvec:
	cmpq		%rax, %rcx
	jae		.Lreduce
	vmovupd		(%rsi,%rcx,8), %ymm1	/* unaligned 4-double load       */
	vmulpd		%ymm1, %ymm1, %ymm1	/* square each lane              */
	vaddpd		%ymm1, %ymm0, %ymm0	/* accumulate                    */
	addq		$4, %rcx
	jmp		.Lvec

	/*
	 * Horizontal reduction of ymm0 into the low lane of xmm0.
	 */
.Lreduce:
	vextractf128	$1, %ymm0, %xmm1	/* upper 128 bits                 */
	vaddpd		%xmm1, %xmm0, %xmm0	/* 4 -> 2 lanes                   */
	vunpckhpd	%xmm0, %xmm0, %xmm1	/* high double -> low of xmm1     */
	vaddsd		%xmm1, %xmm0, %xmm0	/* 2 -> 1 lane                    */

	/*
	 * Scalar tail: i = rcx .. n-1
	 */
	.p2align 4
.Lsca:
	cmpq		%rdi, %rcx
	jae		.Ldone
	vmovsd		(%rsi,%rcx,8), %xmm1
	vmulsd		%xmm1, %xmm1, %xmm1
	vaddsd		%xmm1, %xmm0, %xmm0
	incq		%rcx
	jmp		.Lsca

.Ldone:
	vsqrtsd		%xmm0, %xmm0, %xmm0	/* sqrt(sum of squares)          */
	vzeroupper
	ret

	.size	nrm2, .-nrm2

	.section	.note.GNU-stack,"",@progbits
