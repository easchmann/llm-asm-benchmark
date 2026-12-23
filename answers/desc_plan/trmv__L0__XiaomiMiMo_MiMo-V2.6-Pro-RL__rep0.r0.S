/* trmv — y[i] = sum_{j<=i} L[i*n+j] * x[j],  L row-major n x n, n >= 1.
 *
 * void trmv(long n, const double *L, const double *x, double *y);
 * SysV AMD64:  n=%rdi, L=%rsi, x=%rdx, y=%rcx.
 *
 * NOTE (fix to the plan): VEX-encoded vmulpd / vaddpd with a *memory*
 * operand require a 32-byte-aligned operand and fault on misalignment.
 * The base pointers are only 8-byte aligned, so every vector block is
 * explicitly loaded with vmovupd into registers and the multiply/add are
 * done register-register.
 *
 * x and y are contiguous, so row i's dot product with x[0..i] is a plain
 * dot of two contiguous double vectors of length m = i+1; every read stays
 * within j <= i for both L (upper triangle is never touched) and x.
 *
 * Only caller-saved registers are used; no stack frame, no calls.
 */

	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	movq	$1, %r8			/* m = i+1 = 1..n  (valid length of row) */
.Lrow:
	movq	%r8, %rax
	shrq	$2, %rax		/* q = m >> 2 : number of 4-double blocks */
	movq	%r8, %r10
	andq	$3, %r10		/* r = m & 3  : scalar tail length */
	xorq	%r9, %r9		/* o = 0 : byte offset into the row == into x */
	vxorpd	%xmm0, %xmm0, %xmm0	/* A accumulator (4 doubles) */
	vxorpd	%xmm1, %xmm1, %xmm1	/* B accumulator (4 doubles) */
	vxorpd	%xmm5, %xmm5, %xmm5	/* scalar tail accumulator */

	cmpq	$2, %rax
	jb	2f			/* fewer than 2 blocks: skip the unrolled loop */

	/* ---- vector loop: 2 blocks (64 bytes) per iteration ---- */
	.p2align 4
1:
	vmovupd	(%rsi,%r9,1), %ymm2	/* L[i, o/8 .. o/8+3]  (unaligned) */
	vmovupd	(%rdx,%r9,1), %ymm3	/* x[o/8 .. o/8+3]     (unaligned) */
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	vmovupd	32(%rsi,%r9,1), %ymm2	/* next block of the row */
	vmovupd	32(%rdx,%r9,1), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1

	addq	$64, %r9		/* o += 64 */
	subq	$2, %rax		/* q -= 2 */
	cmpq	$2, %rax
	jae	1b

2:
	/* ---- one leftover 4-double block (q == 1) ---- */
	testq	%rax, %rax
	jz	4f
	vmovupd	(%rsi,%r9,1), %ymm2
	vmovupd	(%rdx,%r9,1), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$32, %r9

4:
	/* ---- scalar tail: the remaining r = m & 3 elements (0..3) ---- */
	testq	%r10, %r10
	jz	6f
	.p2align 4
5:
	vmovsd	(%rdx,%r9,1), %xmm2	/* x[j] */
	vmulsd	(%rsi,%r9,1), %xmm2, %xmm2	/* L[i,j] * x[j] */
	vaddsd	%xmm2, %xmm5, %xmm5
	addq	$8, %r9
	decq	%r10
	jnz	5b

6:
	/* ---- horizontal reduction and store ---- */
	vaddpd	%ymm1, %ymm0, %ymm0	/* (s0, s1, s2, s3) */
	vextractf128	$1, %ymm0, %xmm4	/* (s2, s3) */
	vaddpd	%xmm4, %xmm0, %xmm0	/* (s0+s2, s1+s3) */
	vunpckhpd %xmm0, %xmm0, %xmm4	/* (s1+s3, s1+s3) */
	vaddsd	%xmm4, %xmm0, %xmm0	/* sum of all 4 lanes */
	vaddsd	%xmm5, %xmm0, %xmm0	/* plus the scalar tail sum */
	vmovsd	%xmm0, (%rcx)		/* y[i] */

	/* ---- next row ---- */
	leaq	(%rsi,%rdi,8), %rsi	/* row i+1 = row i + 8*n bytes */
	addq	$8, %rcx		/* &y[i+1] */
	incq	%r8			/* m += 1 */
	cmpq	%rdi, %r8		/* while m <= n */
	jbe	.Lrow

	vzeroupper
	ret
	.size	trmv, .-trmv

	.section	.note.GNU-stack,"",@progbits
