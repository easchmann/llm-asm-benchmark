/*
 * void prefix_sum(long n, const long *a, long *out)
 *
 *   rdi = n, rsi = a, rdx = out   (System V AMD64)
 *
 * Inclusive prefix sum: out[i] = a[0] + a[1] + ... + a[i].
 *
 * Strategy:
 *   - AVX2 main loop, 4 longs per iteration. Local Hillis-Steele scan
 *     of the block (byte shift + add, then permute/blend + add), then
 *     add the running total broadcast into all lanes, store, and
 *     broadcast the top lane as the new carry.
 *   - Scalar tail for the remaining n mod 4 elements (also covers
 *     n < 4), running total kept in rax.
 *
 * No memory constants, no calls, no stack use, only caller-saved
 * registers; every vector memory access is unaligned-safe (vmovdqu).
 */

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	xorl	%ecx, %ecx		/* i = 0 */
	vpxor	%ymm2, %ymm2, %ymm2	/* carry vector C = 0 */
	vpxor	%ymm3, %ymm3, %ymm3	/* constant zero vector */
	movq	%rdi, %r8
	andq	$-4, %r8		/* nv = n & ~3 (vector bound) */
	testq	%r8, %r8
	je	.Lcarry			/* n < 4: skip vector loop */

	.p2align 4
.Lvloop:
	/* V = a[i..i+3] = [x0, x1, x2, x3] */
	vmovdqu	(%rsi,%rcx,8), %ymm0
	/* T = [0, x0, 0, x2] (byte shift within each 128-bit lane) */
	vpslldq	$8, %ymm0, %ymm1
	/* V = [x0, x0+x1, x2, x2+x3] */
	vpaddq	%ymm1, %ymm0, %ymm0
	/* T = [V0, V0, V1, V1] */
	vpermq	$0x50, %ymm0, %ymm1
	/* T = [0, 0, V1, V1] */
	vblendpd $0xC, %ymm1, %ymm3, %ymm1
	/* V = full local scan [s0, s1, s2, s3]; s3 = block total */
	vpaddq	%ymm1, %ymm0, %ymm0
	/* V += running total from all previous blocks */
	vpaddq	%ymm2, %ymm0, %ymm0
	/* out[i..i+3] = V */
	vmovdqu	%ymm0, (%rdx,%rcx,8)
	/* C = broadcast of s3 + old carry (lane 3) into all lanes */
	vpermq	$0xFF, %ymm0, %ymm2
	addq	$4, %rcx
	cmpq	%r8, %rcx
	jb	.Lvloop

.Lcarry:
	/* rax = running total (0 if the vector loop never ran) */
	vmovq	%xmm2, %rax
	cmpq	%rdi, %rcx
	jae	.Ldone			/* n multiple of 4: no tail */

	.p2align 4
.Ltail:
	/* rax += a[i]; out[i] = rax */
	movq	(%rsi,%rcx,8), %r9
	addq	%r9, %rax
	movq	%rax, (%rdx,%rcx,8)
	addq	$1, %rcx
	cmpq	%rdi, %rcx
	jb	.Ltail

.Ldone:
	vzeroupper
	ret
	.size	prefix_sum, .-prefix_sum

	.section .note.GNU-stack,"",@progbits
