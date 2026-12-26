/*
 * double nrm2(long n, const double *x)
 *
 * Returns sqrt(sum_{i=0..n-1} x[i]^2).
 *
 * System V ABI:
 *   %rdi = n, %rsi = x
 *   result returned in %xmm0
 *
 * Implementation notes:
 *   - Four 256-bit AVX accumulators (%ymm0-%ymm3), 16 doubles per main
 *     iteration, then a 4-wide loop, then a scalar tail.
 *   - Squaring with vmulpd, accumulation with vaddpd (no FMA, since FMA
 *     is not part of AVX2).
 *   - Unaligned loads throughout (only 8-byte alignment is guaranteed).
 *   - Square root done in hardware with vsqrtsd; no function calls.
 *   - Only caller-saved registers are touched; no stack frame needed.
 *   - Element index in %rax runs in units of doubles; the scale-8
 *     addressing mode converts it to bytes.
 *   - No load reads past element n-1:
 *       main loop needs i <= (n&-16)-16, scalar cleanup i < n.
 */

	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	/* zero the four vector accumulators */
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	/* i = 0; n16 = n & -16; n4 = n & -4 */
	xorl	%eax, %eax		/* i = 0 */
	movq	%rdi, %rdx
	andq	$-16, %rdx		/* n16: multiple-of-16 bound */
	movq	%rdi, %rcx
	andq	$-4, %rcx		/* n4:  multiple-of-4 bound  */

	/* ---- Loop 1: unrolled main loop, 16 doubles per iteration ---- */
.Lloop16:
	cmpq	%rdx, %rax		/* while (i < n16) */
	jae	.Ldone16
	vmovupd	(%rsi,%rax,8), %ymm4	/* x[i+ 0.. 3] */
	vmovupd	32(%rsi,%rax,8), %ymm5	/* x[i+ 4.. 7] */
	vmovupd	64(%rsi,%rax,8), %ymm6	/* x[i+ 8..11] */
	vmovupd	96(%rsi,%rax,8), %ymm7	/* x[i+12..15] */
	vmulpd	%ymm4, %ymm4, %ymm4	/* square each block */
	vmulpd	%ymm5, %ymm5, %ymm5
	vmulpd	%ymm6, %ymm6, %ymm6
	vmulpd	%ymm7, %ymm7, %ymm7
	vaddpd	%ymm4, %ymm0, %ymm0	/* four independent accumulators */
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3
	addq	$16, %rax		/* i += 16 (128 bytes) */
	jmp	.Lloop16
.Ldone16:

	/* ---- Loop 2: vector loop, 4 doubles per iteration ---- */
.Lloop4:
	cmpq	%rcx, %rax		/* while (i < n4) */
	jae	.Ldone4
	vmovupd	(%rsi,%rax,8), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$4, %rax		/* i += 4 (32 bytes) */
	jmp	.Lloop4
.Ldone4:

	/* ---- Horizontal reduction of the four accumulators ---- */
	vaddpd	%ymm1, %ymm0, %ymm0	/* ymm0 += ymm1 */
	vaddpd	%ymm3, %ymm2, %ymm2	/* ymm2 += ymm3 */
	vaddpd	%ymm2, %ymm0, %ymm0	/* ymm0 += ymm2: 4 lane sums */

	vextractf128 $1, %ymm0, %xmm1	/* high 128 bits -> xmm1 */
	vaddpd	%xmm1, %xmm0, %xmm0	/* xmm0 = [s01, s23] */

	vunpckhpd %xmm0, %xmm0, %xmm1	/* xmm1 low = xmm0 high double */
	vaddsd	%xmm1, %xmm0, %xmm0	/* xmm0 low = total sum so far */

	/* ---- Loop 3: scalar tail, remaining n & 3 elements ---- */
.Lloop1:
	cmpq	%rdi, %rax		/* while (i < n) */
	jae	.Ldone1
	vmovsd	(%rsi,%rax,8), %xmm1	/* x[i] */
	vmulsd	%xmm1, %xmm1, %xmm1	/* x[i]^2 */
	vaddsd	%xmm1, %xmm0, %xmm0	/* accumulate into total */
	addq	$1, %rax		/* i += 1 (8 bytes) */
	jmp	.Lloop1
.Ldone1:

	/* ---- final square root and return ---- */
	vsqrtsd	%xmm0, %xmm0, %xmm0	/* sqrt(total) */
	vzeroupper
	ret
	.size	nrm2, .-nrm2

	/* mark stack as non-executable */
	.section .note.GNU-stack,"",@progbits
